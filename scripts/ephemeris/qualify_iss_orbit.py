#!/usr/bin/env python3
"""ISS orbit inputs and the preregistered element-age comparison (Phase 17, ISS-04).

The rules are written in docs/iss-orbit-qualification.md and were committed before
any score was computed from a real capture. Validation tooling only; nothing here
ships in the app. Standard library only.

  self-test  synthetic GP and OEM bytes: validation, refusals, the scoring rule and
             the capture rules with a fake transport. It reads no cache and sends
             nothing over the network.
  capture    one GET of the CelesTrak element set and one of the NASA OEM, kept in
             the git-ignored data/reference-cache/. --oem-only skips CelesTrak.
             Never retries; any status but 200 stops that source until looked into.
  inventory  what is held and what is missing: captured, needs-capture or blocked.
             Reads the cache only.
  compare    the age comparison. The verdict comes from the amended ISS-only criterion of
             docs/iss-orbit-qualification.md section 8: each older element set is replayed
             with the app's own SGP4 propagator (Dart, through validate_iss_orbit.dart)
             forward against a later fresh element set near that set's epoch, and the later
             set back against the older one; only a truth set fetched on or after
             2026-12-28T03:41:00Z counts, the rest are diagnostics. The NASA OEM is a secondary
             check that runs only on a release created on or after that time, can only block
             and never qualifies. The section 3 comparison against the NASA states (moved to
             EME2000 by the ERFA route, checked against a separate CSPICE one) is still printed
             under legacyOemRule as a diagnostic that decides nothing. No production limit is
             enabled by any verdict (productionLimitEnabled is always false). --report exits 0
             for any well-formed verdict (qualified, blocked or pending) and 1 for a failed
             tool or unusable input; --require-qualified exits 1 unless a passing eligible
             window is recorded. Needs the pinned wheels of scripts/ephemeris/requirements.txt
             and `dart`; without them the report says so and the verdict is blocked.
             Live values stay in the git-ignored cache and out of the printed report.
"""
import argparse
import contextlib
import csv
import datetime
import hashlib
import importlib.util
import io
import json
import math
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / 'data/reference-cache'

NORAD = '25544'
COSPAR = '1998-067-A'
GP_COSPAR = '1998-067A'  # CelesTrak writes the same designator without the second hyphen.

MAX_GP_BYTES = 16 * 1024
MAX_OEM_BYTES = 8 * 1024 * 1024

# Predeclared in docs/iss-orbit-qualification.md. Change there first, never to make a result pass.
WINDOWS_DAYS = (1, 2, 3, 5, 7, 10, 14)
LIMIT_DEGREES = 0.25
MAX_LEAD_SECONDS = 72 * 3600
MAX_GAP_SECONDS = 8 * 60
MIN_ELEMENT_SETS = 3
# Amended ISS-only criterion, preregistered in docs/iss-orbit-qualification.md section 8 on 2026-12-25.
# The self-test fails if one of these is not the number written there. Change the doc first, never to pass.
AMENDED_LIMIT_DEGREES = 2.0
FRESH_SET_UNCERTAINTY_KM = 2.0
FRESH_SET_UNCERTAINTY_SOURCE = ('a stated judgement of docs/iss-orbit-qualification.md section 8.4: '
                                'not a NASA statement and not read from any file')
FRESH_MAX_AGE_AT_FETCH = datetime.timedelta(hours=24)
TRUTH_HALF_WINDOW = datetime.timedelta(hours=6)
TRUTH_STEP = datetime.timedelta(minutes=5)
COUNTING_FROM = datetime.datetime(2026, 12, 28, 3, 41, 0, tzinfo=datetime.timezone.utc)
# Frame and replay controls, fixed in docs/iss-orbit-qualification.md and satellite-qualification.md.
FRAME_CONTROL_KM = 0.01
SGP4_CONTROL_KM = 0.01
SGP4_CONTROL_KM_S = 1e-5
INTERPOLATION_KM = 0.1

# WGS72, as the element sets are fitted.
MU_KM3_S2 = 398600.8
EARTH_RADIUS_KM = 6378.135
DAY = 86400.0

# Plausibility bounds: they catch wrong units and another object, not orbit error.
RADIUS_KM = (6500.0, 7400.0)
SPEED_KM_S = (7.0, 8.2)
GP_RANGES = {
    'MEAN_MOTION': (14.0, 17.0), 'ECCENTRICITY': (0.0, 0.05), 'INCLINATION': (51.0, 52.5),
    'RA_OF_ASC_NODE': (0.0, 360.0), 'ARG_OF_PERICENTER': (0.0, 360.0),
    'MEAN_ANOMALY': (0.0, 360.0), 'BSTAR': (-1.0, 1.0),
}
UTC = datetime.timezone.utc

# Contact string of the capture: product and version only, nothing personal.
USER_AGENT = 'Astr/1.0.0'
ELEMENT_SPACING = datetime.timedelta(hours=72)
OEM_SPACING = datetime.timedelta(hours=24)
SOURCES = {
    'gp': {'ledger': ('iss-gp-capture', 'GP CSV CATNR=25544 forward capture from 2026-12-20'),
           'url': 'https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=CSV',
           'folder': 'celestrak-gp/iss-{}', 'file': 'iss-gp.csv', 'limit': MAX_GP_BYTES, 'spacing': ELEMENT_SPACING},
    'oem': {'ledger': ('nasa-iss-oem', 'public OEM releases captured forward from 2026-12-20'),
            'url': 'https://nasa-public-data.s3.amazonaws.com/iss-coords/current/ISS_OEM/ISS.OEM_J2K_EPH.txt',
            'folder': 'nasa-iss-oem/{}', 'file': 'ISS.OEM_J2K_EPH.txt', 'limit': MAX_OEM_BYTES,
            'spacing': OEM_SPACING},
}


class Refused(ValueError):
    """An input that may not be used, with the reason."""


class ToolFailure(ValueError):
    """The validation tool itself failed (for example the Dart replay). It is never a refused pair."""


def refuse(condition, reason):
    if condition:
        raise Refused(reason)


def check_digest(data, sha256):
    refuse(hashlib.sha256(data).hexdigest() != sha256, 'digest does not match the ledger')


def text_of(data, limit):
    refuse(not data, 'empty input')
    refuse(len(data) > limit, f'input exceeds {limit} bytes')
    refuse(not data.endswith(b'\n'), 'input is truncated: no final line end')
    try:
        return data.decode('utf-8')
    except UnicodeDecodeError:
        raise Refused('input is not UTF-8 text') from None


def utc_time(value):
    """A UTC calendar or day-of-year stamp. An offset would be another time zone and is refused."""
    stamp = value[:-1] if value.endswith('Z') else value
    refuse(len(stamp) < 17 or '+' in stamp or '-' in stamp.partition('T')[2], f'not a UTC time: {value!r}')
    whole, _, fraction = stamp.partition('.')
    refuse(bool(fraction) and not fraction.isdigit(), f'not a UTC time: {value!r}')
    shape = '%Y-%jT%H:%M:%S' if len(whole.partition('T')[0]) == 8 else '%Y-%m-%dT%H:%M:%S'
    try:
        moment = datetime.datetime.strptime(whole, shape)
    except ValueError:
        raise Refused(f'not a UTC time: {value!r}') from None
    return moment.replace(tzinfo=UTC, microsecond=int(fraction[:6].ljust(6, '0')) if fraction else 0)


def number(value, name):
    try:
        result = float(value)
    except (TypeError, ValueError):
        raise Refused(f'{name} is not a number') from None
    refuse(not math.isfinite(result), f'{name} is not finite')
    return result


def parse_gp(data):
    """One CelesTrak GP CSV element set for the ISS."""
    lines = text_of(data, MAX_GP_BYTES).splitlines()
    refuse(len(lines) != 2, 'expected one header and exactly one element set')
    try:
        header, values = list(csv.reader(lines, strict=True))
    except (csv.Error, ValueError):
        raise Refused('unreadable CSV') from None
    refuse(len(set(header)) != len(header) or len(values) != len(header), 'columns do not match the row')
    row = dict(zip(header, values))
    needed = ['OBJECT_NAME', 'OBJECT_ID', 'EPOCH', 'EPHEMERIS_TYPE', 'NORAD_CAT_ID', *GP_RANGES]
    missing = [name for name in needed if not row.get(name)]
    refuse(bool(missing), f'missing columns: {", ".join(missing)}')
    refuse(row['NORAD_CAT_ID'] != NORAD, 'another catalogue number')
    refuse(row['OBJECT_ID'] != GP_COSPAR, 'another international designator')
    refuse(row['EPHEMERIS_TYPE'] != '0', 'not an SGP4 element set')
    for name, expected in (('CENTER_NAME', 'EARTH'), ('REF_FRAME', 'TEME'),
                           ('TIME_SYSTEM', 'UTC'), ('MEAN_ELEMENT_THEORY', 'SGP4')):
        refuse(row.get(name, expected).upper() != expected, f'unsupported {name}')
    elements = {name: number(row[name], name) for name in GP_RANGES}
    for name, (low, high) in GP_RANGES.items():
        refuse(not low <= elements[name] <= high, f'{name} outside its range')
    return {'epoch': utc_time(row['EPOCH']), 'elements': elements}


def vector_norm(values):
    return math.sqrt(sum(value * value for value in values))


def parse_oem(data):
    """A CCSDS OEM for the ISS: Earth centre, EME2000, UTC, kilometres and kilometres per second."""
    header, segments, comments = {}, [], []
    state, meta, rows = 'header', {}, []

    def close():
        for key in ('OBJECT_NAME', 'OBJECT_ID', 'CENTER_NAME', 'REF_FRAME', 'TIME_SYSTEM',
                    'START_TIME', 'STOP_TIME'):
            refuse(not meta.get(key), f'metadata lacks {key}')
        refuse(meta['OBJECT_ID'] != COSPAR, 'another international designator')
        refuse(meta['CENTER_NAME'].upper() != 'EARTH', 'unsupported centre')
        refuse(meta['REF_FRAME'] != 'EME2000', 'unsupported reference frame')
        refuse(meta['TIME_SYSTEM'] != 'UTC', 'unsupported time system')
        start, stop = utc_time(meta['START_TIME']), utc_time(meta['STOP_TIME'])
        refuse(not rows, 'segment has no states')
        refuse(rows[0][0] != start or rows[-1][0] != stop, 'input is truncated: states do not span the segment')
        usable = (utc_time(meta.get('USEABLE_START_TIME', meta['START_TIME'])),
                  utc_time(meta.get('USEABLE_STOP_TIME', meta['STOP_TIME'])))
        refuse(not start <= usable[0] < usable[1] <= stop, 'usable interval outside the segment')
        refuse(bool(segments) and start < segments[-1]['stop'], 'segments overlap')
        segments.append({'start': start, 'stop': stop, 'usable': usable, 'states': list(rows)})

    for line in (raw.strip() for raw in text_of(data, MAX_OEM_BYTES).splitlines()):
        if not line:
            continue
        if line.startswith('COMMENT'):
            comments.append(line[len('COMMENT'):].strip())
        elif state == 'covariance':
            state = 'states' if line == 'COVARIANCE_STOP' else state
        elif line == 'META_START':
            refuse(state == 'meta', 'metadata block not closed')
            if state == 'states':
                close()
            state, meta, rows = 'meta', {}, []
        elif line == 'META_STOP':
            refuse(state != 'meta', 'unexpected META_STOP')
            state = 'states'
        elif line == 'COVARIANCE_START':
            refuse(state != 'states', 'unexpected covariance block')
            state = 'covariance'
        elif state in ('header', 'meta'):
            key, separator, value = line.partition('=')
            target = header if state == 'header' else meta
            refuse(not separator or key.strip() in target, f'unreadable or repeated keyword line in {state}')
            target[key.strip()] = value.strip()
        else:
            fields = line.split()
            refuse(len(fields) not in (7, 10), 'input is truncated or malformed: incomplete state line')
            when = utc_time(fields[0])
            refuse(bool(rows) and when <= rows[-1][0], 'state times do not increase')
            values = [number(field, 'state') for field in fields[1:7]]
            position, velocity = tuple(values[:3]), tuple(values[3:])
            refuse(not RADIUS_KM[0] <= vector_norm(position) <= RADIUS_KM[1], 'position is not in kilometres')
            refuse(not SPEED_KM_S[0] <= vector_norm(velocity) <= SPEED_KM_S[1],
                   'velocity is not in kilometres per second')
            rows.append((when, position, velocity))
    refuse(state != 'states', 'input is truncated: no complete segment')
    close()
    refuse(not header.get('CCSDS_OEM_VERS'), 'not a CCSDS OEM')
    refuse(not header.get('CREATION_DATE') or not header.get('ORIGINATOR'), 'release provenance is missing')
    refuse(not comments, 'manoeuvre metadata is absent')
    return {'created': utc_time(header['CREATION_DATE']), 'originator': header['ORIGINATOR'],
            'segments': segments, 'comments': comments}


def reference_states(releases):
    """Native states by time, each from the usable release with the smallest lead or lag."""
    chosen = {}
    for release in releases:
        for segment in release['segments']:
            for when, position, _ in segment['states']:
                lead = (when - release['created']).total_seconds()
                if not segment['usable'][0] <= when <= segment['usable'][1] or lead > MAX_LEAD_SECONDS:
                    continue
                rank = (abs(lead), -release['created'].timestamp())
                if when not in chosen or rank < chosen[when][0]:
                    chosen[when] = (rank, position, lead)
    return [(when, position, lead) for when, (_, position, lead) in sorted(chosen.items())]


def age_samples(epoch, releases, predicted, manoeuvres=()):
    """(age in seconds, position difference in km, counts) at every native reference state.

    [predicted] takes a UTC time and returns a position in EME2000, kilometres. A state on
    the far side of a listed manoeuvre from the element epoch is kept but never counts.
    """
    samples = []
    for when, position, _ in reference_states(releases):
        low, high = sorted((epoch, when))
        counts = not any(low <= at <= high for at in manoeuvres)
        difference = vector_norm([a - b for a, b in zip(predicted(when), position)])
        samples.append(((when - epoch).total_seconds(), difference, counts))
    return samples


def perigee_altitude_km(elements):
    motion = elements['MEAN_MOTION'] * 2 * math.pi / DAY
    return (MU_KM3_S2 / motion ** 2) ** (1 / 3) * (1 - elements['ECCENTRICITY']) - EARTH_RADIUS_KM


def angle_degrees(difference_km, uncertainty_km, perigee_km):
    return math.degrees(math.atan((difference_km + uncertainty_km) / perigee_km))


def reach(samples, side):
    """Seconds from the epoch, on one side, that counting states run with no gap over the maximum."""
    reached = 0.0
    for age in sorted(side * age for age, _, counts in samples if counts and side * age >= 0):
        if age - reached > MAX_GAP_SECONDS:
            break
        reached = age
    return reached


def covered(samples, days):
    """Both sides of the epoch hold counting states to [days]."""
    return all(reach(samples, side) >= days * DAY - MAX_GAP_SECONDS for side in (1, -1))


def select_window(sets, uncertainty_km):
    """The preregistered rule. [sets] is one (perigee altitude km, samples) per element set."""
    if uncertainty_km is None:
        return {'verdict': 'blocked', 'windowDays': None, 'reason': 'reference uncertainty not bounded'}
    best = None
    for days in WINDOWS_DAYS:
        if any(angle_degrees(difference, uncertainty_km, perigee) > LIMIT_DEGREES
               for perigee, samples in sets
               for age, difference, counts in samples if counts and abs(age) <= days * DAY):
            break
        if sum(covered(samples, days) for _, samples in sets) >= MIN_ELEMENT_SETS:
            best = days
    return {'verdict': 'qualified' if best else 'blocked', 'windowDays': best,
            'reason': None if best else 'no window is both fully covered and within the limit'}


# --- amended criterion: a later fresh element set as the reference (docs section 8) ----------

def check_pair(older, truth):
    """Refuse a pair that may not be scored (section 8.5). Each argument holds 'gp' and 'fetched'."""
    refuse(truth['fetched'] <= older['fetched'] or truth['gp']['epoch'] <= older['gp']['epoch'],
           'the truth set is not later than the older set')
    refuse(truth['fetched'].date() == older['fetched'].date(),
           'the truth set was fetched on the same date as the older set')
    refuse(truth['fetched'] - older['fetched'] < ELEMENT_SPACING,
           'the truth set was fetched less than 72 hours after the older set')
    refuse(truth['fetched'] - truth['gp']['epoch'] > FRESH_MAX_AGE_AT_FETCH,
           'the truth set was older than the freshness cap at its fetch')
    refuse(older['fetched'] - older['gp']['epoch'] > FRESH_MAX_AGE_AT_FETCH,
           'the older set was older than the freshness cap at its fetch')


def truth_instants(centre):
    """The centre plus or minus the half window, at the truth step."""
    count = int(TRUTH_HALF_WINDOW / TRUTH_STEP)
    return [centre + TRUTH_STEP * step for step in range(-count, count + 1)]


def pair_samples(older, truth, propagate):
    """(perigee altitude km of the propagated set, signed age in seconds, distance km), both signs.

    Forward: the older set at positive age against the truth set near its own epoch. Backward: the later
    set at negative age against the older set near its epoch. [propagate] takes a gp and instants and
    returns TEME positions, raising Refused when a state is missing. Both sets are in one frame, so no
    transform enters the distance.
    """
    forward, backward = truth_instants(truth['gp']['epoch']), truth_instants(older['gp']['epoch'])
    instants = forward + backward
    first, second = propagate(older['gp'], instants), propagate(truth['gp'], instants)
    refuse(len(first) != len(instants) or len(second) != len(instants), 'a propagation returned the wrong number of states')
    samples = []
    for index, when in enumerate(instants):
        distance = vector_norm([a - b for a, b in zip(first[index], second[index])])
        propagated = older if index < len(forward) else truth
        samples.append((perigee_altitude_km(propagated['gp']['elements']),
                        (when - propagated['gp']['epoch']).total_seconds(), distance))
    return samples


def build_pairs(sets, manoeuvres, propagate):
    """(counting pairs, diagnostic pairs, refused reasons) over the counted element sets, oldest first.

    A pair counts only if its truth set was fetched on or after COUNTING_FROM; the others are diagnostics.
    """
    held = sorted((item for item in sets if item['counts']), key=lambda item: item['fetched'])
    counting, diagnostic, refused_pairs = [], [], []
    for index, older in enumerate(held):
        for truth in held[index + 1:]:
            try:
                check_pair(older, truth)
                low, high = older['gp']['epoch'] - TRUTH_HALF_WINDOW, truth['gp']['epoch'] + TRUTH_HALF_WINDOW
                refuse(any(low <= at <= high for at in manoeuvres), 'a listed manoeuvre lies between the two epochs')
                samples = pair_samples(older, truth, propagate)
            except Refused as reason:
                refused_pairs.append(f'{zulu(older["fetched"])} to {zulu(truth["fetched"])}: {reason}')
                continue
            entry = {'older': older, 'truth': truth, 'samples': samples}
            (counting if truth['fetched'] >= COUNTING_FROM else diagnostic).append(entry)
    return counting, diagnostic, refused_pairs


def pair_angles(pair, uncertainty_km):
    return [(age, angle_degrees(distance, uncertainty_km, perigee)) for perigee, age, distance in pair['samples']]


def select_window_amended(pairs, uncertainty_km):
    """Section 8.6 over the counting [pairs]. An unstated uncertainty blocks."""
    if uncertainty_km is None:
        return {'verdict': 'blocked', 'windowDays': None, 'reason': 'reference uncertainty not stated',
                'windows': [], 'setsInCountingPairs': 0}
    angled = [pair_angles(pair, uncertainty_km) for pair in pairs]
    everywhere = {pair['older']['fetched'] for pair in pairs} | {pair['truth']['fetched'] for pair in pairs}
    windows, best, failed = [], None, False
    for days in WINDOWS_DAYS:
        limit = days * DAY
        inside = [angle for angles in angled for age, angle in angles if abs(age) <= limit]
        failed = failed or any(angle > AMENDED_LIMIT_DEGREES for angle in inside)
        supporting = [pair for pair, angles in zip(pairs, angled)
                      if all(angle <= AMENDED_LIMIT_DEGREES for _, angle in angles)
                      and all(max((side * age for age, _ in angles if side * age > 0), default=0.0) >= limit
                              for side in (1, -1))]
        distinct = {pair['older']['fetched'] for pair in supporting} | {pair['truth']['fetched'] for pair in supporting}
        supported = len(distinct) >= MIN_ELEMENT_SETS
        if supported and not failed:
            best = days
        windows.append({'days': days, 'supportingPairs': len(supporting), 'setsSupporting': len(distinct),
                        'setsRequired': MIN_ELEMENT_SETS, 'supported': supported, 'failed': failed,
                        'worstAngleDegInside': round(max(inside), 3) if inside else None})
    reason = None if best else ('no counting pair yet' if not pairs
                                else 'no window is both supported by three element sets and within the limit')
    return {'verdict': 'qualified' if best else 'blocked', 'windowDays': best, 'reason': reason,
            'windows': windows, 'setsInCountingPairs': len(everywhere)}


def amended_assessment(sets, manoeuvres, propagate):
    """The amended rule over the held [sets]: its report block, the diagnostic pairs and the production flag."""
    counting, diagnostic, refused_pairs = build_pairs(sets, manoeuvres, propagate)
    chosen = select_window_amended(counting, FRESH_SET_UNCERTAINTY_KM)
    if chosen['windowDays']:
        verdict = 'qualified'
    elif chosen['setsInCountingPairs'] >= MIN_ELEMENT_SETS:
        verdict = 'blocked'
    else:
        verdict = 'pending'
    reason = chosen['reason']
    if reason == 'no counting pair yet' or verdict == 'pending':
        reason = (f'{chosen["setsInCountingPairs"]} of {MIN_ELEMENT_SETS} element sets are in counting pairs; '
                  f'a counting pair needs a truth set fetched on or after {zulu(COUNTING_FROM)}')
    diagnostics = []
    for pair in diagnostic:
        angles = pair_angles(pair, FRESH_SET_UNCERTAINTY_KM)
        worst = max(angle for _, angle in angles)
        diagnostics.append({'olderFetchedUtc': zulu(pair['older']['fetched']),
                            'truthFetchedUtc': zulu(pair['truth']['fetched']),
                            'ageDays': round(max(abs(age) for age, _ in angles) / DAY, 2),
                            'worstAngleDeg': round(worst, 3), 'withinLimit': worst <= AMENDED_LIMIT_DEGREES})
    return {
        'amendedRule': {
            'limitDegrees': AMENDED_LIMIT_DEGREES, 'uncertaintyKm': FRESH_SET_UNCERTAINTY_KM,
            'uncertaintySource': FRESH_SET_UNCERTAINTY_SOURCE, 'countingFromUtc': zulu(COUNTING_FROM),
            'countingPairs': len(counting), 'diagnosticPairCount': len(diagnostic), 'refusedPairs': refused_pairs,
            'setsInCountingPairs': chosen['setsInCountingPairs'], 'windows': chosen['windows'],
            'verdict': verdict, 'windowDays': chosen['windowDays'], 'reason': reason},
        'diagnosticPairs': diagnostics,
        # Nothing here enables a limit, whatever the verdict: that is plan 17-07 Task 3, by the owner (section 8.10).
        'productionLimitEnabled': False}


def fresh_releases(releases):
    """Releases created on or after the cutoff: the only ones the secondary NASA check may use (section 8.7)."""
    return [release for release in releases if release['created'] >= COUNTING_FROM]


def secondary_check(evidence, window_days):
    """The secondary NASA check. [evidence] is (perigee, samples) per element set against fresh releases only.

    The diagnostic angle carries no uncertainty, since NASA states none. A failure blocks; a pass qualifies nothing.
    """
    days = window_days or WINDOWS_DAYS[0]
    angles = [angle_degrees(difference, 0.0, perigee) for perigee, samples in evidence
              for age, difference, counts in samples if counts and abs(age) <= days * DAY]
    if not angles:
        return {'status': 'not run', 'reason': 'no release created on or after the cutoff covers the window'}
    worst = max(angles)
    return {'status': 'pass' if worst <= AMENDED_LIMIT_DEGREES else 'fail', 'windowDays': days,
            'diagnosticMaxAngleDeg': round(worst, 3), 'limitDegrees': AMENDED_LIMIT_DEGREES}


def compose_verdict(amended, secondary, reasons):
    """Section 8.8. [reasons] are input, right or control failures. Returns (verdict, windowDays, reasons)."""
    rule = amended['amendedRule']
    found = list(reasons)
    if secondary['status'] == 'fail':
        found.append('the secondary NASA check exceeds the limit inside the chosen window')
    if rule['verdict'] != 'qualified' and rule['reason']:
        found.append(rule['reason'])
    if found and (reasons or secondary['status'] == 'fail'):
        return 'blocked', None, found
    if rule['verdict'] == 'qualified':
        return 'qualified', rule['windowDays'], found
    return rule['verdict'], None, found


# --- capture and inventory -------------------------------------------------

def disposition(source):
    """Whether the ledger of docs/observing-reference-inputs.md allows this local use."""
    spec = importlib.util.spec_from_file_location(
        'observing_inputs', Path(__file__).with_name('check_observing_reference_inputs.py'))
    ledger_module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ledger_module)
    ledger = ledger_module.load(ledger_module.DOC.read_text())
    problems = ledger_module.errors(ledger)
    refuse(bool(problems), f'the input ledger is invalid: {problems[:1]}')
    return ledger_module.may_acquire(ledger, *SOURCES[source]['ledger'], 'local_reference')


def read_manifest(cache):
    path = cache / 'manifest.json'
    return json.loads(path.read_text()) if path.is_file() else {'files': {}}


def write_manifest(cache, manifest):
    partial = cache / 'manifest.json.partial'
    partial.write_text(json.dumps(manifest, indent=1, sort_keys=True) + '\n')
    partial.replace(cache / 'manifest.json')


def records(manifest, source):
    """Cached downloads of one source, oldest first."""
    url = SOURCES[source]['url']
    found = [(name, entry) for name, entry in manifest['files'].items() if entry.get('url') == url]
    return sorted(found, key=lambda item: item[1]['retrieved_utc'])


def stopped(manifest, source):
    """A status other than 200 that nobody has written a finding for."""
    return next((entry for _, entry in records(manifest, source)
                 if entry['http_status'] != 200 and not entry.get('investigated')), None)


def zulu(moment):
    return moment.strftime('%Y-%m-%dT%H:%M:%SZ')


def curl_get(url, target, limit):
    """One GET. No redirect is followed, nothing is retried and no user settings are read."""
    run = subprocess.run(
        ['curl', '-q', '-sS', '--compressed', '--max-time', '60', '--max-filesize', str(limit),
         '-A', USER_AGENT, '-o', str(target), '-w', '%{http_code}', url],
        capture_output=True, text=True, check=False)
    status = int(run.stdout) if run.stdout.isdigit() else 0
    return status, run.stderr.strip() if run.returncode else ''


def capture(cache, wanted, allowed, fetch, now):
    """Fetch each wanted source once. Returns one line per source; raises before a disallowed request."""
    manifest = read_manifest(cache)
    # Every rule is checked for every source before the first request.
    skipped = []
    for source in wanted:
        spec = SOURCES[source]
        refuse(not allowed(source), f'{spec["ledger"][0]}: the ledger does not allow this use')
        stop = stopped(manifest, source)
        refuse(stop is not None, f'{spec["ledger"][0]}: stopped by HTTP {stop and stop["http_status"]} on '
               f'{stop and stop["retrieved_utc"]}; look into it and record the finding first')
        held = records(manifest, source)
        if held:
            due = utc_time(held[-1][1]['retrieved_utc']) + spec['spacing']
            # A release saved on its own must not hold back a due element set.
            if now() < due and source == 'oem' and len(wanted) > 1:
                skipped.append(source)
                continue
            refuse(now() < due, f'{spec["ledger"][0]}: already held; not due before {zulu(due)}')
    report = [f'{SOURCES[source]["ledger"][0]}: not requested, a release was saved under 24 hours ago'
              for source in skipped]
    for source in (name for name in wanted if name not in skipped):
        spec = SOURCES[source]
        moment = now()
        folder = spec['folder'].format(moment.strftime('%Y%m%dT%H%M%SZ'))
        target = cache / folder / spec['file']
        target.parent.mkdir(parents=True, exist_ok=False)
        status, problem = fetch(spec['url'], target, spec['limit'])
        refuse(status == 0, f'{spec["ledger"][0]}: no HTTP answer ({problem}); nothing was retried')
        data = target.read_bytes() if target.is_file() else b''
        entry = {'bytes': len(data), 'http_status': status, 'retrieved_utc': zulu(moment),
                 'sha256': hashlib.sha256(data).hexdigest(), 'url': spec['url']}
        fault = f'HTTP {status}' if status != 200 else problem
        if not fault:
            try:
                if source == 'gp':
                    entry['element_epoch'] = parse_gp(data)['epoch'].isoformat()
                else:
                    release = parse_oem(data)
                    entry['created'] = release['created'].isoformat()
                    entry['usable'] = [[at.isoformat() for at in segment['usable']] for segment in release['segments']]
            except Refused as reason:
                fault = str(reason)
        if fault:
            entry['rejected'] = fault
        manifest['files'][f'{folder}/{spec["file"]}'] = entry
        write_manifest(cache, manifest)
        report.append(f'{spec["url"]} HTTP {status} at {entry["retrieved_utc"]} sha256 {entry["sha256"]}')
        refuse(bool(fault), f'{report[-1]}: not usable ({fault}); no further request')
    return report


def held_bytes(cache, name, entry, limit):
    path = (cache / name).resolve()
    refuse(cache.resolve() not in path.parents or not path.is_file(), f'{name}: cached file is missing')
    refuse(path.stat().st_size > limit, f'{name}: exceeds {limit} bytes')
    data = path.read_bytes()
    check_digest(data, entry['sha256'])
    return data


def inventory(cache, allowed):
    """What the cache holds. A missing or altered file is an error; one that fails the checks is listed.

    Held bytes are judged by the current checks, so a corrected check needs no new request.
    """
    manifest = read_manifest(cache)
    blockers, releases, elements = [], [], []
    for source, spec in SOURCES.items():
        if not allowed(source):
            blockers.append(f'{spec["ledger"][0]}: the ledger does not allow this use')
        stop = stopped(manifest, source)
        if stop:
            blockers.append(f'{spec["ledger"][0]}: stopped by HTTP {stop["http_status"]} on {stop["retrieved_utc"]}')
    if blockers:
        return {'verdict': 'blocked', 'blockers': blockers}
    rejected = []

    def judged(source, parse):
        for name, entry in records(manifest, source):
            if entry['http_status'] != 200:
                continue
            data = held_bytes(cache, name, entry, SOURCES[source]['limit'])
            try:
                yield name, entry, parse(data)
            except Refused as reason:
                rejected.append(f'{name}: {reason}')

    for name, entry, release in judged('oem', parse_oem):
        release['record'] = (name, entry)
        releases.append(release)
    counted = []
    covering = {days: 0 for days in WINDOWS_DAYS}
    for name, entry, gp in judged('gp', parse_gp):
        fetched = utc_time(entry['retrieved_utc'])
        counts = all(entry['sha256'] != other['sha256'] and gp['epoch'] != other['epoch']
                     and fetched - other['fetched'] >= ELEMENT_SPACING for other in counted)
        if counts:
            counted.append({'sha256': entry['sha256'], 'epoch': gp['epoch'], 'fetched': fetched})
        # Coverage from the held releases alone: differences are not computed here.
        states = age_samples(gp['epoch'], releases, lambda _: (0.0, 0.0, 0.0))
        for days in WINDOWS_DAYS:
            covering[days] += counts and covered(states, days)
        elements.append({
            'file': name, 'retrievedUtc': entry['retrieved_utc'], 'sha256': entry['sha256'],
            'elementEpochUtc': gp['epoch'].isoformat(), 'counts': counts,
            'referenceCoverageDays': {'before': round(reach(states, -1) / DAY, 2),
                                      'after': round(reach(states, 1) / DAY, 2)},
        })
    missing = MIN_ELEMENT_SETS - len(counted)
    last = max((item['fetched'] for item in counted), default=None)
    return {
        # Captured: enough element sets, and the shortest window covered by enough of them.
        'verdict': 'captured' if missing <= 0 and covering[WINDOWS_DAYS[0]] >= MIN_ELEMENT_SETS else 'needs-capture',
        'setsCoveringWindowDays': {str(days): count for days, count in covering.items()},
        'elementSets': elements,
        'releases': [{
            'file': release['record'][0], 'retrievedUtc': release['record'][1]['retrieved_utc'],
            'sha256': release['record'][1]['sha256'], 'createdUtc': release['created'].isoformat(),
            'usableUtc': [[at.isoformat() for at in segment['usable']] for segment in release['segments']],
            'commentLines': len(release['comments']),
        } for release in releases],
        'countedElementSets': len(counted),
        'missingElementSets': max(missing, 0),
        'earliestNextElementCapturesUtc': [zulu(last + ELEMENT_SPACING * step) for step in range(1, missing + 1)]
        if last else [],
        'rejected': rejected,
        'openGates': ['the NASA release states no accuracy; the amended method uses a stated U (section 8.4)',
                      'coverage does not yet exclude manoeuvres listed in a release',
                      f'no counting evidence yet: a truth set must be fetched on or after {zulu(COUNTING_FROM)} (section 8)',
                      'no production age limit is enabled'],
    }


# --- self-test -------------------------------------------------------------

EPOCH = datetime.datetime(2026, 1, 10, tzinfo=UTC)
GP_HEADER = ('OBJECT_NAME,OBJECT_ID,EPOCH,MEAN_MOTION,ECCENTRICITY,INCLINATION,RA_OF_ASC_NODE,'
             'ARG_OF_PERICENTER,MEAN_ANOMALY,EPHEMERIS_TYPE,CLASSIFICATION_TYPE,NORAD_CAT_ID,'
             'ELEMENT_SET_NO,REV_AT_EPOCH,BSTAR,MEAN_MOTION_DOT,MEAN_MOTION_DDOT')
GP_ROW = ('SYNTHETIC ISS,1998-067A,2026-01-10T00:00:00.000000,15.49,0.0005,51.64,10,20,30,0,U,25544,'
          '999,1,0.0001,0.0001,0')
SYNTHETIC_GP = f'{GP_HEADER}\r\n{GP_ROW}\r\n'.encode()
RADIUS = 6791.0
RATE = math.sqrt(398600.4418 / RADIUS ** 3)


def circle(when):
    """A synthetic circular orbit, standing in for both the reference and the propagator."""
    angle = RATE * (when - EPOCH).total_seconds()
    tilt = math.radians(51.64)
    return (RADIUS * math.cos(angle), RADIUS * math.sin(angle) * math.cos(tilt),
            RADIUS * math.sin(angle) * math.sin(tilt))


def stamp(when):
    return when.strftime('%Y-%m-%dT%H:%M:%S.000')


def synthetic_oem(first=-1.0, last=1.0, created=None):
    """A release holding one synthetic arc from [first] to [last] days about the test epoch."""
    start = EPOCH + datetime.timedelta(days=first)
    steps = int(round((last - first) * DAY / 240))
    lines = []
    for step in range(steps + 1):
        when = start + datetime.timedelta(seconds=240 * step)
        ahead, behind = circle(when + datetime.timedelta(seconds=0.5)), circle(when - datetime.timedelta(seconds=0.5))
        state = [*circle(when), *(a - b for a, b in zip(ahead, behind))]
        lines.append(f'{stamp(when)} ' + ' '.join(f'{value:.9f}' for value in state))
    end = start + datetime.timedelta(seconds=240 * steps)
    return '\n'.join([
        'CCSDS_OEM_VERS = 2.0', f'CREATION_DATE = {stamp(created or EPOCH)}', 'ORIGINATOR = SYNTHETIC',
        'META_START', 'OBJECT_NAME = ISS', f'OBJECT_ID = {COSPAR}', 'CENTER_NAME = Earth',
        'REF_FRAME = EME2000', 'TIME_SYSTEM = UTC', f'START_TIME = {stamp(start)}',
        f'USEABLE_START_TIME = {stamp(start)}', f'USEABLE_STOP_TIME = {stamp(end)}',
        f'STOP_TIME = {stamp(end)}', 'META_STOP', 'COMMENT synthetic manoeuvre list: none',
        *lines, '']).encode()


def self_test():
    failures, checks = [], [0]
    guard = hashlib.sha256(SATELLITE_OBSERVING.read_bytes()).hexdigest() if SATELLITE_OBSERVING.is_file() else None

    def expect(condition, message):
        checks[0] += 1
        if not condition:
            failures.append(message)

    def refused(label, reason, call, *arguments):
        try:
            call(*arguments)
        except Refused as problem:
            expect(reason in str(problem), f'{label}: refused for another reason ({problem})')
        else:
            expect(False, f'{label}: accepted')

    gp = parse_gp(SYNTHETIC_GP)
    data = synthetic_oem()
    oem = parse_oem(data)
    check_digest(data, hashlib.sha256(data).hexdigest())
    perigee = perigee_altitude_km(gp['elements'])
    expect(gp['epoch'] == EPOCH, 'synthetic epoch misread')
    expect(400 < perigee < 430, f'perigee altitude {perigee}')
    expect(len(oem['segments'][0]['states']) == 721, 'synthetic arc length')

    refused('another catalogue number', 'catalogue number', parse_gp, SYNTHETIC_GP.replace(b',25544,', b',25545,'))
    refused('another GP designator', 'designator', parse_gp, SYNTHETIC_GP.replace(GP_COSPAR.encode(), b'1998-067B'))
    refused('SGP4-XP elements', 'SGP4', parse_gp, SYNTHETIC_GP.replace(b',0,U,', b',4,U,'))
    refused('zoned GP epoch', 'UTC', parse_gp, SYNTHETIC_GP.replace(b'00.000000,', b'00.000000+05:30,'))
    refused('two element sets', 'exactly one', parse_gp, SYNTHETIC_GP + f'{GP_ROW}\r\n'.encode())
    refused('truncated GP', 'truncated', parse_gp, SYNTHETIC_GP[:-20])
    refused('oversize GP', 'exceeds', parse_gp, b'x' * MAX_GP_BYTES + b'\n')

    def changed(old, new):
        return data.replace(old.encode(), new.encode(), 1)

    refused('another OEM designator', 'designator', parse_oem, changed(f'OBJECT_ID = {COSPAR}', 'OBJECT_ID = 1998-067-B'))
    refused('TEME reference', 'frame', parse_oem, changed('EME2000', 'TEME'))
    refused('Earth-fixed reference', 'frame', parse_oem, changed('EME2000', 'ITRF2000'))
    refused('another time system', 'time system', parse_oem, changed('TIME_SYSTEM = UTC', 'TIME_SYSTEM = TDB'))
    refused('another centre', 'centre', parse_oem, changed('CENTER_NAME = Earth', 'CENTER_NAME = MARS'))
    refused('zoned state time', 'UTC', parse_oem, changed('\n2026-01-09T00:04:00.000', '\n2026-01-09T00:04:00.000+01:00'))
    refused('no manoeuvre metadata', 'manoeuvre', parse_oem, changed('COMMENT synthetic manoeuvre list: none\n', ''))
    lines = data.decode().splitlines(keepends=True)
    metres = lines[-5].split()
    metres = ' '.join([metres[0], *(f'{float(value) * 1000:.6f}' for value in metres[1:])]) + '\n'
    refused('metre units', 'kilometres', parse_oem, ''.join(lines[:-5] + [metres] + lines[-4:]).encode())
    refused('truncated at a line', 'truncated', parse_oem, ''.join(lines[:-30]).encode())
    refused('truncated in a line', 'truncated', parse_oem, data[:-40])
    refused('truncated in the header', 'truncated', parse_oem, ''.join(lines[:6]).encode())
    refused('oversize OEM', 'exceeds', parse_oem, b'x' * MAX_OEM_BYTES + b'\n')
    refused('digest mismatch', 'digest', check_digest, data + b'\n', hashlib.sha256(data).hexdigest())

    # A state outside the usable interval, or further ahead of its release than 72 h, is not used.
    narrowed = parse_oem(changed(f'USEABLE_STOP_TIME = {stamp(EPOCH + datetime.timedelta(days=1))}',
                                 f'USEABLE_STOP_TIME = {stamp(EPOCH)}'))
    expect(max(when for when, _, _ in reference_states([narrowed])) == EPOCH, 'unusable states were used')
    stale = parse_oem(synthetic_oem(created=EPOCH - datetime.timedelta(days=5)))
    expect(not reference_states([stale]), 'a release more than 72 h old was used')
    later = EPOCH + datetime.timedelta(hours=12)
    both = reference_states([oem, parse_oem(synthetic_oem(created=later))])
    expect([lead for when, _, lead in both if when == later] == [0.0], 'nearest release not chosen')

    # One matched arc end to end: a half-kilometre offset passes, two kilometres do not.
    def offset(kilometres):
        return lambda when: tuple(v * (1 + kilometres / RADIUS) for v in circle(when))

    good = age_samples(gp['epoch'], [oem], offset(0.5))
    expect(abs(max(d for _, d, _ in good) - 0.5) < 1e-6, 'matched difference')
    expect(select_window([(perigee, good)] * 3, 0.0)['windowDays'] == 1, 'covered one-day arc not selected')
    expect(select_window([(perigee, good)] * 2, 0.0)['verdict'] == 'blocked', 'two element sets sufficed')
    expect(select_window([(perigee, good)] * 3, None)['verdict'] == 'blocked', 'unbounded reference qualified')
    expect(select_window([(perigee, good)] * 3, 1.4)['verdict'] == 'blocked', 'uncertainty not reserved')
    expect(select_window([(perigee, age_samples(EPOCH, [oem], offset(2.0)))] * 3, 0.0)['verdict'] == 'blocked',
           'a failing arc qualified')
    one_sided = [sample for sample in good if sample[0] >= 0]
    expect(not covered(one_sided, 1), 'one side of the epoch counted as covered')
    gapped = [sample for sample in good if not 3600 < sample[0] < 4800]
    expect(not covered(gapped, 1), 'a gap counted as covered')
    moved = age_samples(EPOCH, [oem], offset(0.5), manoeuvres=[EPOCH + datetime.timedelta(hours=6)])
    expect(not covered(moved, 1) and covered(good, 1), 'states beyond a manoeuvre counted')

    # A passing short window with a longer one that fails on a single native state.
    long_arc = age_samples(EPOCH, [parse_oem(synthetic_oem(-2.0, 2.0, EPOCH - datetime.timedelta(days=1))),
                                   parse_oem(synthetic_oem(-2.0, 2.0))], offset(0.5))
    expect(covered(long_arc, 2), 'two releases did not cover two days')
    spoiled = [(age, 3.0 if age == 1.5 * DAY else difference, counts) for age, difference, counts in long_arc]
    expect(select_window([(perigee, long_arc)] * 3, 0.0)['windowDays'] == 2, 'covered two-day arc not selected')
    expect(select_window([(perigee, spoiled)] * 3, 0.0)['windowDays'] == 1, 'the shorter window was not kept')

    comparison_self_test(expect, perigee, good, oem)
    amended_self_test(expect, refused, perigee)
    capture_self_test(expect, refused)
    # The tool must never touch the production age map (T-17-13).
    expect(guard is None or hashlib.sha256(SATELLITE_OBSERVING.read_bytes()).hexdigest() == guard,
           'the self-test changed the production age map')

    for failure in failures:
        print(f'FAIL {failure}', file=sys.stderr)
    if not failures:
        print(f'ok   {checks[0]} checks: synthetic arc accepted and scored; bad inputs refused')
    return 1 if failures else 0


def comparison_self_test(expect, perigee, good, oem):
    """Manoeuvres, interpolation, the verdicts and the exit codes, on synthetic arcs. No Dart, no network."""
    stamp_at = EPOCH + datetime.timedelta(hours=3)
    release = dict(oem, comments=['COMMENT-free text', f'Reboost burn at {stamp(stamp_at)}'])
    listed, problems = manoeuvre_times([release])
    expect(listed == [stamp_at] and not problems, 'a manoeuvre time was not read')
    listed, problems = manoeuvre_times([dict(oem, comments=['planned reboost, time to follow'])])
    expect(not listed and len(problems) == 1, 'a manoeuvre comment without a time was not flagged')
    two = dict(oem, segments=[oem['segments'][0], dict(oem['segments'][0], start=EPOCH + datetime.timedelta(days=2))])
    expect(manoeuvre_times([two])[0] == [EPOCH + datetime.timedelta(days=2)], 'a segment break was not a manoeuvre')

    worst, tried = interpolation_error([oem])
    expect(tried > 100 and worst <= INTERPOLATION_KM, f'interpolation of a smooth arc: {worst} over {tried}')
    expect(interpolation_error([oem], [EPOCH])[1] < tried, 'samples around a manoeuvre were interpolated')
    expect(interpolation_error([oem], [EPOCH + datetime.timedelta(minutes=10 * k) for k in range(-144, 145)])[1] == 0,
           'every sample was interpolated across manoeuvres')
    nodes = [(t, (t ** 3, t ** 2, t), (3 * t * t, 2 * t, 1.0)) for t in (-2.0, -1.0, 1.0, 3.0)]
    expect(max(abs(a - b) for a, b in zip(hermite(nodes, 0.5), (0.125, 0.25, 0.5))) < 1e-12, 'hermite inexact on a cubic')

    # Verdicts: qualified only with three covering sets and a stated bound.
    sets = [(perigee, good)] * 3
    expect(assess(sets, (0.0, 'test'))['verdict'] == 'qualified', 'three covered sets with a bound were not qualified')
    expect(assess(sets, (None, 'none'))['verdict'] == 'blocked', 'no bound did not block')
    failing = assess([(perigee, age_samples(EPOCH, [oem], lambda when: tuple(v * (1 + 2.0 / RADIUS) for v in circle(when))))] * 3,
                     (0.0, 'test'))
    expect(failing['verdict'] == 'blocked' and any('shortest candidate window' in r for r in failing['reasons']),
           'a window that fails before any uncertainty was not reported')
    expect(assess(sets[:2], (0.0, 'test'))['verdict'] == 'pending', 'two sets were not pending')
    expect(exit_code(assess(sets, (0.0, 'test')), True) == 0, 'a qualified result failed require-qualified')
    expect(exit_code(assess(sets, (None, 'none')), True) == 1, 'a blocked result passed require-qualified')
    expect(exit_code(assess(sets, (None, 'none')), False) == 0, 'a blocked report exited non-zero')
    expect(exit_code({'verdict': 'qualified', 'windowDays': None}, True) == 1, 'a qualified verdict without a window passed')

    with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()) as out:
        empty = Path(folder)
        report = compare(False, cache=empty, tools=(None, 'test'))
        strict = compare(True, cache=empty, tools=(None, 'test'))
    answer = json.loads(out.getvalue().split('\n}\n')[0] + '\n}')
    expect(report == 0 and strict == 1, 'report and require-qualified exit codes on an empty cache')
    expect(answer['verdict'] == 'blocked' and answer['windowDays'] is None and answer['reasons']
           and 'nextDue' in answer and 'uncertaintyKm' in answer, 'the report is not well formed')

    tools, _ = frame_tools()
    if tools:
        routes = FrameRoutes(tools)
        gap = routes.control([EPOCH + datetime.timedelta(hours=7 * step) for step in range(40)])
        expect(gap <= FRAME_CONTROL_KM, f'the frame routes disagree by {gap} km')
        print(f'ok   frame routes agree on a synthetic control')
    else:
        print('note frame-route self-check not run: pinned wheels are not installed')


# Amended criterion, synthetic only: no Dart, no cache, no network.
DRIFT_KM_PER_DAY = 3.0
SATELLITE_OBSERVING = ROOT / 'lib/features/catalog/data/services/satellite_observing.dart'
QUALIFICATION_DOC = ROOT / 'docs/iss-orbit-qualification.md'


def synthetic_set(epoch, lag_hours=12):
    """A held element set with its own epoch, fetched [lag_hours] after it (the shape held_evidence returns)."""
    text = SYNTHETIC_GP.replace(b'2026-01-10T00:00:00.000000', epoch.strftime('%Y-%m-%dT%H:%M:%S.%f').encode())
    return {'gp': parse_gp(text), 'counts': True, 'fetched': epoch + datetime.timedelta(hours=lag_hours)}


def drifting(rate=lambda age_days: DRIFT_KM_PER_DAY * age_days, bias=None):
    """A synthetic propagator: the circle moved along track by [rate] of the set's own age, in days.

    [bias] maps an epoch to a constant extra shift in km. No Dart is involved.
    """
    def propagate(gp, instants):
        extra = (bias or {}).get(gp['epoch'], 0.0)
        tilt = math.radians(51.64)
        states = []
        for when in instants:
            shift = rate((when - gp['epoch']).total_seconds() / DAY) + extra
            angle = RATE * (when - EPOCH).total_seconds() + shift / RADIUS
            states.append((RADIUS * math.cos(angle), RADIUS * math.sin(angle) * math.cos(tilt),
                           RADIUS * math.sin(angle) * math.sin(tilt)))
        return states
    return propagate


def amended_self_test(expect, refused, perigee):
    def at(days):
        return COUNTING_FROM + datetime.timedelta(days=days)

    def chain(*days, lag=12):
        return [synthetic_set(at(day), lag) for day in days]

    def windows_of_report(report):
        return {window['days']: window for window in report['amendedRule']['windows']}

    def offset(kilometres):
        return lambda when: tuple(v * (1 + kilometres / RADIUS) for v in circle(when))

    not_run = {'status': 'not run'}

    # Refusals, one reason each.
    start = datetime.datetime(2026, 12, 1, 10, 0, tzinfo=UTC)
    older = synthetic_set(start)
    refused('truth not later', 'not later', check_pair, synthetic_set(start + datetime.timedelta(days=4)), older)
    refused('same date', 'same date', check_pair, synthetic_set(start, 10),
            synthetic_set(start + datetime.timedelta(hours=4), 8))
    refused('under 72 hours', '72 hours', check_pair, older, synthetic_set(start + datetime.timedelta(days=2)))
    refused('truth over the cap', 'truth set was older than the freshness cap', check_pair, older,
            synthetic_set(start + datetime.timedelta(days=4), 25))
    refused('older over the cap', 'older set was older than the freshness cap', check_pair,
            synthetic_set(start, 25), synthetic_set(start + datetime.timedelta(days=5)))
    try:
        check_pair(older, synthetic_set(start + datetime.timedelta(days=4), 24))
        at_cap = True
    except Refused:
        at_cap = False
    expect(at_cap, 'a truth set exactly at the cap was refused')
    expect(len(truth_instants(start)) == 145 and truth_instants(start)[0] == start - TRUTH_HALF_WINDOW
           and truth_instants(start)[1] - truth_instants(start)[0] == TRUTH_STEP, 'truth instants')

    # Only a truth set fetched on or after the cutoff counts; an earlier pair is a diagnostic and never vetoes.
    mixed = chain(-6.5, -3.0, 0.0, 3.5, 7.0)
    biased = drifting(bias={mixed[0]['gp']['epoch']: 20.0})
    report = amended_assessment(mixed, [], biased)
    rule, by_days = report['amendedRule'], windows_of_report(report)
    expect(rule['countingPairs'] == 9 and rule['diagnosticPairCount'] == 1 and not rule['refusedPairs'],
           f'pair counts: {rule["countingPairs"]} counting, {rule["diagnosticPairCount"]} diagnostic')
    expect(len(report['diagnosticPairs']) == 1 and report['diagnosticPairs'][0]['withinLimit'] is False
           and report['diagnosticPairs'][0]['truthFetchedUtc'] < zulu(COUNTING_FROM), 'diagnostic pair not reported')
    expect(rule['windowDays'] == 3 and rule['verdict'] == 'qualified', f'window chosen: {rule["windowDays"]}')
    expect(by_days[5]['failed'] is False and by_days[5]['supported'] is False and by_days[7]['failed'] is True,
           'a failing diagnostic pair vetoed a window, or the long window did not fail')
    expect(report['productionLimitEnabled'] is False, 'a qualified assessment enabled a production limit')
    expect(compose_verdict(report, not_run, [])[:2] == ('qualified', 3), 'a qualified rule did not compose')

    # A truth fetched exactly at the cutoff counts; just before it does not.
    edge = [synthetic_set(at(-7.0), 12), synthetic_set(at(-0.5), 12)]
    expect(amended_assessment(edge, [], drifting())['amendedRule']['countingPairs'] == 1, 'a fetch at the cutoff did not count')
    expect(amended_assessment([edge[0], synthetic_set(at(-0.51), 12)], [], drifting())['amendedRule']['countingPairs'] == 0,
           'a fetch before the cutoff counted')

    # A short passing window beats a longer failing one.
    four = chain(0.0, 3.5, 7.0, 10.5)
    report = amended_assessment(four, [], drifting())
    by_days = windows_of_report(report)
    expect(report['amendedRule']['countingPairs'] == 6 and report['amendedRule']['windowDays'] == 3,
           f'short pass, long fail: {report["amendedRule"]["windowDays"]}')
    expect(by_days[5]['supported'] is False and by_days[5]['failed'] is False and by_days[7]['failed'] is True
           and by_days[14]['failed'] is True, 'window 5 should be unsupported and window 7 failed')

    # Both signed sides: a pair that passes forward and fails backward supports nothing.
    asymmetric = drifting(rate=lambda age_days: 2.0 * age_days if age_days >= 0 else 9.0 * age_days)
    three = chain(0.0, 3.5, 7.0)
    samples = pair_samples(three[0], three[1], asymmetric)
    forward = [angle_degrees(d, FRESH_SET_UNCERTAINTY_KM, p) for p, age, d in samples if age > 0]
    backward = [angle_degrees(d, FRESH_SET_UNCERTAINTY_KM, p) for p, age, d in samples if age < 0]
    expect(max(forward) <= AMENDED_LIMIT_DEGREES < max(backward), 'the asymmetric propagator is not asymmetric')
    report = amended_assessment(three, [], asymmetric)
    expect(report['amendedRule']['windowDays'] is None and report['amendedRule']['verdict'] == 'blocked'
           and not any(window['supported'] for window in report['amendedRule']['windows']),
           'a pair that fails on one sign supported a window')
    expect(compose_verdict(report, not_run, [])[0] == 'blocked', 'three sets and no window were not blocked')

    def hand(first, second, ages):
        return {'older': {'fetched': at(first)}, 'truth': {'fetched': at(second)},
                'samples': [(perigee, age, 1.0) for age in ages]}

    one_sign = [hand(0, 3, [3.5 * DAY, 3.6 * DAY]), hand(3, 6, [3.5 * DAY, 3.6 * DAY]), hand(0, 6, [3.5 * DAY])]
    both = [hand(0, 3, [3.5 * DAY, -3.6 * DAY]), hand(3, 6, [3.5 * DAY, -3.6 * DAY]), hand(0, 6, [3.5 * DAY, -3.5 * DAY])]
    expect(select_window_amended(one_sign, FRESH_SET_UNCERTAINTY_KM)['windowDays'] is None,
           'pairs that reach one sign supported a window')
    expect(select_window_amended(both, FRESH_SET_UNCERTAINTY_KM)['windowDays'] == 3, 'pairs on both signs did not support')
    expect(select_window_amended(both, None)['verdict'] == 'blocked', 'an unstated uncertainty did not block')

    # Three distinct element sets are needed.
    pair = chain(0.0, 3.5)
    report = amended_assessment(pair, [], drifting())
    expect(report['amendedRule']['countingPairs'] == 1 and report['amendedRule']['windowDays'] is None
           and report['amendedRule']['verdict'] == 'pending', 'one passing pair was not pending')
    expect(compose_verdict(report, {'status': 'pass'}, [])[0] == 'pending', 'a passing secondary check qualified')

    # A listed manoeuvre between the epochs stops a pair counting.
    report = amended_assessment(pair, [at(1.0)], drifting())
    expect(report['amendedRule']['countingPairs'] == 0 and len(report['amendedRule']['refusedPairs']) == 1
           and 'manoeuvre' in report['amendedRule']['refusedPairs'][0], 'a manoeuvre did not stop the pair')
    missing_state = amended_assessment(pair, [], lambda gp, instants: refuse(True, 'no state at some instants'))
    expect(missing_state['amendedRule']['countingPairs'] == 0 and len(missing_state['amendedRule']['refusedPairs']) == 1,
           'a missing state did not refuse the pair')

    # End to end on two sets fetched before the cutoff: pending, with one diagnostic and no count.
    early = chain(-8.0, -4.0)
    for rate in (DRIFT_KM_PER_DAY, 6.0):
        report = amended_assessment(early, [], drifting(rate=lambda age_days, r=rate: r * age_days))
        answer = compose_verdict(report, not_run, [])
        expect(report['amendedRule']['countingPairs'] == 0 and report['amendedRule']['diagnosticPairCount'] == 1
               and answer[0] == 'pending' and answer[1] is None, f'two early sets were not pending (rate {rate})')
    shown = {'verdict': 'pending', 'windowDays': None}
    expect(exit_code(shown, False) == 0 and exit_code(shown, True) == 1, 'a pending report exit code')

    # The secondary NASA check: fresh releases only, can only block, never qualifies.
    old_release, new_release = parse_oem(synthetic_oem()), parse_oem(synthetic_oem(created=COUNTING_FROM))
    expect(fresh_releases([old_release, new_release]) == [new_release] and not fresh_releases([old_release]),
           'a release created before the cutoff was fresh')
    expect(secondary_check([], 3)['status'] == 'not run', 'no evidence did not read not run')
    near = [(perigee, age_samples(EPOCH, [new_release], offset(0.5)))]
    far = [(perigee, age_samples(EPOCH, [new_release], offset(20.0)))]
    expect(secondary_check(near, 3)['status'] == 'pass' and secondary_check(far, 3)['status'] == 'fail',
           'the secondary check did not pass and fail')
    expect(secondary_check(near, None)['windowDays'] == WINDOWS_DAYS[0], 'the secondary check ignored the 1-day default')
    qualified = amended_assessment(mixed, [], biased)
    expect(compose_verdict(qualified, secondary_check(far, 3), [])[0] == 'blocked', 'a failed secondary check did not block')
    expect(compose_verdict(qualified, secondary_check(near, 3), [])[0] == 'qualified', 'a passed secondary check blocked')
    expect(compose_verdict(report, secondary_check(near, 3), [])[0] == 'pending', 'the secondary check qualified on its own')
    expect(compose_verdict(qualified, not_run, ['a control failed'])[0] == 'blocked', 'a failed control did not block')
    expect(qualified['productionLimitEnabled'] is False, 'production flag')

    # The next capture is listed while no window is chosen, and never before the cutoff.
    held = [dict(item, counts=True) for item in (synthetic_set(datetime.datetime(2026, 12, 20, 4, 0, tzinfo=UTC), 12),
                                                 synthetic_set(datetime.datetime(2026, 12, 25, 3, 41, 2, tzinfo=UTC), 0))]
    expect(next_due(held, [])['elementSetsUtc'] == ['2026-12-28T03:41:02Z'], 'next element capture')
    expect(next_due(held[:1], [])['elementSetsUtc'][0] == zulu(COUNTING_FROM), 'a capture was listed before the cutoff')
    expect(len(next_due(held + [held[1]], [])['elementSetsUtc']) == 1 and not next_due(held + [held[1]], [], True)['elementSetsUtc'],
           'next capture listing when three sets are held')

    # Every constant in the code is the number written in section 8 of the doc.
    if QUALIFICATION_DOC.is_file():
        text = QUALIFICATION_DOC.read_text()
        section = text[text.index('## 8. Amended ISS-only criterion'):] if '## 8. Amended ISS-only criterion' in text else ''
        hours = lambda delta: int(delta.total_seconds() // 3600)
        for needed in (f'{AMENDED_LIMIT_DEGREES} degrees', f'{FRESH_SET_UNCERTAINTY_KM} km',
                       f'{hours(FRESH_MAX_AGE_AT_FETCH)} hours', f'{hours(TRUTH_HALF_WINDOW)} hours',
                       f'{int(TRUTH_STEP.total_seconds() // 60)} minutes', zulu(COUNTING_FROM)):
            expect(needed in section, f'section 8 of the doc does not state {needed!r}')
    else:
        print('note doc pin not run: docs/iss-orbit-qualification.md is absent')


def capture_self_test(expect, refused):
    """The request rules, with a fake transport and a temporary cache."""
    sent = []

    def answering(status):
        def fetch(url, target, limit):
            sent.append(url)
            target.write_bytes(SYNTHETIC_GP if url == SOURCES['gp']['url'] else synthetic_oem())
            return status, ''
        return fetch

    def clock(days):
        return lambda: EPOCH + datetime.timedelta(days=days)

    def yes(_):
        return True

    with tempfile.TemporaryDirectory() as folder:
        cache = Path(folder)
        refused('capture without a disposition', 'ledger', capture, cache, ['gp', 'oem'], lambda _: False,
                answering(200), clock(0))
        expect(not sent, 'a disallowed capture sent a request')
        expect(inventory(cache, yes)['verdict'] == 'needs-capture', 'an empty cache was not needs-capture')
        capture(cache, ['gp', 'oem'], yes, answering(200), clock(0))
        expect(sent == [SOURCES['gp']['url'], SOURCES['oem']['url']], 'not exactly one request per source')
        refused('second element capture', 'not due', capture, cache, ['gp', 'oem'], yes, answering(200), clock(2.9))
        expect(len(sent) == 2, 'an early capture sent a request')
        held = inventory(cache, yes)
        expect(held['verdict'] == 'needs-capture' and held['missingElementSets'] == 2, 'one set read as enough')
        expect(held['earliestNextElementCapturesUtc'] == [zulu(clock(3)()), zulu(clock(6)())], 'due dates')
        expect(held['elementSets'][0]['referenceCoverageDays'] == {'before': 1.0, 'after': 1.0}, 'coverage')
        expect(held['setsCoveringWindowDays']['1'] == 1 and held['setsCoveringWindowDays']['2'] == 0, 'window count')
        capture(cache, ['oem'], yes, answering(200), clock(2.5))
        capture(cache, ['gp', 'oem'], yes, answering(200), clock(3))
        expect(sent[2:] == [SOURCES['oem']['url'], SOURCES['gp']['url']], 'a recent release held back the element set')
        expect(inventory(cache, yes)['countedElementSets'] == 1, 'repeated element bytes counted twice')
        expect(inventory(cache, lambda _: False)['verdict'] == 'blocked', 'a withdrawn right was not blocked')
        name = records(read_manifest(cache), 'oem')[0][0]
        (cache / name).write_bytes(synthetic_oem(-1.0, 0.5))
        refused('altered cached file', 'digest', inventory, cache, yes)

    with tempfile.TemporaryDirectory() as folder:
        cache = Path(folder)
        sent.clear()

        def another_object(url, target, limit):
            sent.append(url)
            target.write_bytes(SYNTHETIC_GP.replace(b',25544,', b',25545,'))
            return 200, ''

        refused('a held answer for another object', 'not usable', capture, cache, ['gp', 'oem'], yes,
                another_object, clock(0))
        held = inventory(cache, yes)
        expect(len(sent) == 1 and held['countedElementSets'] == 0 and len(held['rejected']) == 1,
               'a refused file was counted or followed by a request')

    with tempfile.TemporaryDirectory() as folder:
        cache = Path(folder)
        sent.clear()
        refused('a 503 answer', 'HTTP 503', capture, cache, ['gp', 'oem'], yes, answering(503), clock(0))
        expect(sent == [SOURCES['gp']['url']], 'a request followed a non-200 answer')
        refused('capture after a stop', 'stopped', capture, cache, ['gp'], yes, answering(200), clock(30))
        expect(len(sent) == 1, 'a stopped source was asked again')
        expect(inventory(cache, yes)['verdict'] == 'blocked', 'a stop was not blocked')


# --- comparison ------------------------------------------------------------

MANOEUVRE_WORDS = re.compile(r'\b(man(?:o)?euvre|maneuver|reboost|burn|delta[- ]?v|pdam|dam)\b', re.IGNORECASE)
STAMP_IN_TEXT = re.compile(r'\d{4}-(?:\d{3}|\d{2}-\d{2})T\d{2}:\d{2}:\d{2}(?:\.\d+)?')
ACCURACY_WORDS = re.compile(r'accuracy|uncertaint|covariance|sigma', re.IGNORECASE)
DART_VALIDATOR = ROOT / 'scripts/ephemeris/validate_iss_orbit.dart'
LSK = CACHE / 'naif/naif0012.tls'
LSK_SHA256 = '678e32bdb5a744117a467cd9601cd6b373f0e9bc9bbde1371d5eee39600a039b'


def manoeuvre_times(releases):
    """Manoeuvre instants read from the held releases, and what could not be read.

    A comment naming a manoeuvre must carry a UTC time or the release cannot be used. The start of
    every segment after the first is also treated as a manoeuvre: it only ever excludes more samples.
    """
    times, problems = set(), []
    for release in releases:
        for comment in release['comments']:
            if MANOEUVRE_WORDS.search(comment):
                found = STAMP_IN_TEXT.findall(comment)
                if not found:
                    problems.append('a manoeuvre comment has no readable UTC time')
                times.update(utc_time(text) for text in found)
        times.update(segment['start'] for segment in release['segments'][1:])
    return sorted(times), problems


def reference_uncertainty(releases):
    """(bound in km or None, why). Nothing is read from a file: a bound is stated by the owner on the
    command line, from a NASA accuracy or covariance or other flight-dynamics evidence (rule of section 3)."""
    mentioned = any(ACCURACY_WORDS.search(comment) for release in releases for comment in release['comments'])
    return None, ('a held release mentions accuracy or uncertainty; its number is not read automatically'
                  if mentioned else 'no held release carries a covariance block or states an accuracy')


def hermite(nodes, at):
    """Position at [at] seconds from a Hermite polynomial through [nodes], each (seconds, position, velocity).

    Newton divided differences on doubled nodes, one coordinate at a time. Four nodes give degree 7.
    """
    times = [t for t, _, _ in nodes for _ in (0, 1)]
    result = []
    for axis in range(3):
        values = [position[axis] for _, position, _ in nodes for _ in (0, 1)]
        slopes = [velocity[axis] for _, _, velocity in nodes]
        table = list(values)
        coefficients = [table[0]]
        for order in range(1, len(times)):
            table = [slopes[index // 2] if order == 1 and times[index] == times[index + 1]
                     else (table[index + 1] - table[index]) / (times[index + order] - times[index])
                     for index in range(len(times) - order)]
            coefficients.append(table[0])
        value, factor = 0.0, 1.0
        for order, coefficient in enumerate(coefficients):
            value += coefficient * factor
            factor *= at - times[order]
        result.append(value)
    return tuple(result)


def interpolation_error(releases, manoeuvres=()):
    """Largest error, in km, of reproducing withheld native samples, and how many were tried.

    The withheld state is rebuilt from the two native states either side of it at the native spacing.
    Only inside one segment's usable interval, with equal spacing and clear of every manoeuvre.
    """
    worst, tried = 0.0, 0
    for release in releases:
        for segment in release['segments']:
            states = segment['states']
            for index in range(2, len(states) - 2, 7):
                around = states[index - 2:index + 3]
                steps = {(later[0] - earlier[0]).total_seconds() for earlier, later in zip(around, around[1:])}
                if len(steps) != 1 or any(around[0][0] <= at <= around[-1][0] for at in manoeuvres):
                    continue
                if not (segment['usable'][0] <= around[0][0] and around[-1][0] <= segment['usable'][1]):
                    continue
                zero = around[2][0]
                nodes = [((state[0] - zero).total_seconds(), state[1], state[2]) for state in around if state[0] != zero]
                guess = hermite(nodes, 0.0)
                worst, tried = max(worst, vector_norm([a - b for a, b in zip(guess, around[2][1])])), tried + 1
    return worst, tried


def held_evidence(cache, allowed):
    """(releases, element sets, blockers) in the cache, judged by the current checks.

    A withdrawn right or a stopped source is a blocker, never a qualification. A missing or altered file raises.
    """
    manifest = read_manifest(cache)
    blockers = []
    for source in SOURCES:
        if not allowed(source):
            blockers.append(f'{SOURCES[source]["ledger"][0]}: the ledger does not allow this use')
        stop = stopped(manifest, source)
        if stop:
            blockers.append(f'{SOURCES[source]["ledger"][0]}: stopped by HTTP {stop["http_status"]}')
    if blockers:
        return [], [], blockers
    releases, sets = [], []
    for name, entry in records(manifest, 'oem'):
        if entry['http_status'] == 200:
            try:
                release = parse_oem(held_bytes(cache, name, entry, MAX_OEM_BYTES))
            except Refused:
                continue
            release['digest'], release['fetched'] = entry['sha256'], utc_time(entry['retrieved_utc'])
            releases.append(release)
    counted = []
    for name, entry in records(manifest, 'gp'):
        if entry['http_status'] != 200:
            continue
        try:
            gp = parse_gp(held_bytes(cache, name, entry, MAX_GP_BYTES))
        except Refused:
            continue
        fetched = utc_time(entry['retrieved_utc'])
        counts = all(entry['sha256'] != other['sha256'] and gp['epoch'] != other['epoch']
                     and fetched - other['fetched'] >= ELEMENT_SPACING for other in counted)
        if counts:
            counted.append({'sha256': entry['sha256'], 'epoch': gp['epoch'], 'fetched': fetched})
        sets.append({'gp': gp, 'counts': counts, 'fetched': fetched})
    return releases, sets, []


def windows_of(sets):
    """Per candidate window: element sets covering it, and the worst angle with no uncertainty added.

    The angle is a diagnostic only. It never qualifies anything.
    """
    return [{'days': days, 'setsCovering': sum(covered(samples, days) for _, samples in sets),
             'setsRequired': MIN_ELEMENT_SETS,
             'diagnosticMaxAngleDegWithoutBound': max(
                 (angle_degrees(difference, 0.0, perigee) for perigee, samples in sets
                  for age, difference, counts in samples if counts and abs(age) <= days * DAY), default=None)}
            for days in WINDOWS_DAYS]


def assess(sets, uncertainty, detail=None, counting=None):
    """The preregistered rule over [sets], one (perigee altitude km, samples) per counting element set."""
    chosen = select_window(sets, uncertainty[0])
    windows = windows_of(sets)
    counting = len(sets) if counting is None else counting
    reasons = []
    if counting < MIN_ELEMENT_SETS:
        reasons.append(f'{counting} of {MIN_ELEMENT_SETS} element sets on distinct dates are held')
    if uncertainty[0] is None:
        reasons.append(f'reference uncertainty not bounded: {uncertainty[1]}')
    first = next((w for w in windows if w['days'] == WINDOWS_DAYS[0]), None)
    fails = bool(first and first['diagnosticMaxAngleDegWithoutBound'] is not None
                 and first['diagnosticMaxAngleDegWithoutBound'] > LIMIT_DEGREES)
    if fails:
        # Every element set must pass, so more captures cannot rescue a window an held set already fails.
        reasons.append('a held element set exceeds the limit inside the shortest candidate window '
                       'even before any reference uncertainty is added')
    if chosen['verdict'] == 'blocked' and not reasons:
        reasons.append(chosen['reason'])
    if chosen['verdict'] == 'qualified':
        verdict = 'qualified'
    elif uncertainty[0] is None or fails or counting >= MIN_ELEMENT_SETS:
        verdict = 'blocked'
    else:
        verdict = 'pending'
    return {'verdict': verdict, 'windowDays': chosen['windowDays'], 'reasons': reasons, 'windows': windows,
            'uncertaintyKm': uncertainty[0], 'uncertaintySource': uncertainty[1], **(detail or {})}


def exit_code(report, require_qualified):
    """0 for a well-formed verdict; 1 when a qualified one was demanded and is not recorded."""
    qualified = report.get('verdict') == 'qualified' and bool(report.get('windowDays'))
    return 0 if qualified or not require_qualified else 1


def frame_tools():
    """(erfa, spiceypy) when the pinned wheels are importable, else (None, reason)."""
    try:
        import erfa
        import spiceypy
    except ImportError as problem:
        return None, f'pinned wheels are not installed ({problem.name}); run with the interpreter of requirements.txt'
    return (erfa, spiceypy), None


class FrameRoutes:
    """TEME to EME2000 two separate ways. ERFA: IAU 1976 precession, 1980 nutation and the equation of the
    equinoxes, as matrices. CSPICE: its own dynamic frames for the same models, with the equation of the
    equinoxes rebuilt from CSPICE's nutation matrix. Neither route uses Earth rotation, so no Earth
    orientation file or UT1 enters either side."""

    def __init__(self, tools):
        self.erfa, self.spice = tools
        spice = self.spice
        refuse(not LSK.is_file() or hashlib.sha256(LSK.read_bytes()).hexdigest() != LSK_SHA256,
               'the leap second kernel is missing or differs from its pin')
        spice.kclear()
        spice.furnsh(str(LSK))
        for name, number, family, nutation in (('ASTR_MOD', 1900001, 'MEAN_EQUATOR_AND_EQUINOX_OF_DATE', False),
                                               ('ASTR_TOD', 1900002, 'TRUE_EQUATOR_AND_EQUINOX_OF_DATE', True)):
            lines = [f'FRAME_{name} = {number}', f"FRAME_{number}_NAME = '{name}'", f'FRAME_{number}_CLASS = 5',
                     f'FRAME_{number}_CLASS_ID = {number}', f'FRAME_{number}_CENTER = 399',
                     f"FRAME_{number}_RELATIVE = 'J2000'", f"FRAME_{number}_DEF_STYLE = 'PARAMETERIZED'",
                     f"FRAME_{number}_FAMILY = '{family}'", f"FRAME_{number}_ROTATION_STATE = 'ROTATING'",
                     f"FRAME_{number}_PREC_MODEL = 'EARTH_IAU_1976'", f"FRAME_{number}_OBLIQ_MODEL = 'EARTH_IAU_1980'"]
            if nutation:
                lines.append(f"FRAME_{number}_NUT_MODEL = 'EARTH_IAU_1980'")
            spice.lmpool(lines)

    @staticmethod
    def about_z(angle):
        c, s = math.cos(angle), math.sin(angle)
        return [[c, s, 0.0], [-s, c, 0.0], [0.0, 0.0, 1.0]]

    @staticmethod
    def apply(matrix, vector):
        return tuple(sum(row[i] * vector[i] for i in range(3)) for row in matrix)

    def erfa_route(self, position, when):
        part1, part2 = self.erfa.dtf2d('UTC', when.year, when.month, when.day, when.hour, when.minute,
                                       when.second + when.microsecond / 1e6)
        tt1, tt2 = self.erfa.taitt(*self.erfa.utctai(part1, part2))
        equinoxes = self.erfa.eqeq94(tt1, tt2)
        in_date = self.apply(self.about_z(-equinoxes), position)
        mean_of_date = self.apply(self.erfa.nutm80(tt1, tt2).T.tolist(), in_date)
        return self.apply(self.erfa.pmat76(tt1, tt2).T.tolist(), mean_of_date)

    def cspice_route(self, position, when):
        spice = self.spice
        et = spice.str2et(when.strftime('%Y-%m-%dT%H:%M:%S.%f'))
        nutation = spice.mxm(spice.pxform('J2000', 'ASTR_TOD', et), spice.pxform('ASTR_MOD', 'J2000', et))
        # N = R1(-eps - dEps) R3(-dPsi) R1(eps): its first row is (cos dPsi, -sin dPsi cos eps, -sin dPsi sin eps).
        obliquity = math.atan2(nutation[0][2], nutation[0][1])
        longitude = math.atan2(-nutation[0][1] / math.cos(obliquity), nutation[0][0])
        node = math.radians(125.04452222 - 1934.1362608 * et / (86400.0 * 36525.0))
        equinoxes = longitude * math.cos(obliquity) + math.radians(
            (0.00264 * math.sin(node) + 0.000063 * math.sin(2 * node)) / 3600.0)
        return self.apply(spice.pxform('ASTR_TOD', 'J2000', et), self.apply(self.about_z(-equinoxes), position))

    def control(self, instants):
        """Largest disagreement of the two routes, km, over [instants] and three directions."""
        worst = 0.0
        for when in instants:
            for vector in ((6700.0, 0.0, 0.0), (0.0, -4100.0, 5300.0), (-3900.0, 3500.0, -4200.0)):
                a, b = self.erfa_route(vector, when), self.cspice_route(vector, when)
                worst = max(worst, vector_norm([x - y for x, y in zip(a, b)]))
        return worst

    def evsgp4(self, gp):
        """Reference TEME states from CSPICE's own SGP4, the control of Phase 16 (docs/satellite-qualification.md)."""
        spice, elements = self.spice, gp['elements']
        constants = 60.0 / math.sqrt(EARTH_RADIUS_KM ** 3 / MU_KM3_S2)
        geophys = [1.082616e-3, -2.53881e-6, -1.65597e-6, constants, 120.0, 78.0, EARTH_RADIUS_KM, 1.0]
        et = spice.str2et(gp['epoch'].strftime('%Y-%m-%dT%H:%M:%S.%f'))
        rad = math.radians
        parameters = [0.0, 0.0, elements['BSTAR'], rad(elements['INCLINATION']), rad(elements['RA_OF_ASC_NODE']),
                      elements['ECCENTRICITY'], rad(elements['ARG_OF_PERICENTER']), rad(elements['MEAN_ANOMALY']),
                      elements['MEAN_MOTION'] * 2 * math.pi / 1440.0, et]
        return lambda seconds: spice.evsgp4(et + seconds, geophys, parameters)


def replay_sgp4(gp, offsets):
    """TEME states from the app's Dart propagator, by offset in seconds, or a reason it gave none."""
    request = {'epochUtc': gp['epoch'].strftime('%Y-%m-%dT%H:%M:%S.%fZ'), 'secondsFromEpoch': offsets,
               'elements': {'meanMotion': gp['elements']['MEAN_MOTION'], 'eccentricity': gp['elements']['ECCENTRICITY'],
                            'inclination': gp['elements']['INCLINATION'],
                            'ascendingNode': gp['elements']['RA_OF_ASC_NODE'],
                            'argumentOfPericenter': gp['elements']['ARG_OF_PERICENTER'],
                            'meanAnomaly': gp['elements']['MEAN_ANOMALY'], 'bstar': gp['elements']['BSTAR']}}
    with tempfile.TemporaryDirectory() as folder:
        source, target = Path(folder) / 'request.json', Path(folder) / 'states.json'
        source.write_text(json.dumps(request))
        run = subprocess.run(['dart', 'run', str(DART_VALIDATOR), str(source), str(target)],
                             capture_output=True, text=True, check=False, cwd=ROOT)
        refuse(run.returncode != 0 or not target.is_file(), f'the Dart replay failed: {run.stderr.strip()[:200]}')
        states = json.loads(target.read_text())['states']
    refuse(len(states) != len(offsets), 'the Dart replay returned a different number of states')
    return states


def replay_arc(gp, releases, routes, manoeuvres):
    """One element set against the held reference. Returns (samples, check, problems); values stay local."""
    states = [state for state in reference_states(releases)
              if abs((state[0] - gp['epoch']).total_seconds()) <= max(WINDOWS_DAYS) * DAY]
    offsets = [(when - gp['epoch']).total_seconds() for when, _, _ in states]
    replay = replay_sgp4(gp, offsets)
    problems = []
    refused = [item for item in replay if item[1] is None]
    if refused:
        problems.append(f'the app propagator gave no state at {len(refused)} instants')
    reference = routes.evsgp4(gp)
    position_gap = velocity_gap = 0.0
    for item in replay[:: max(1, len(replay) // 400)]:
        if item[1] is None:
            continue
        state = reference(item[0])
        position_gap = max(position_gap, vector_norm([a - b for a, b in zip(item[1:4], state[:3])]))
        velocity_gap = max(velocity_gap, vector_norm([a - b for a, b in zip(item[4:7], state[3:6])]))
    predicted = {state[0]: routes.erfa_route(item[1:4], state[0])
                 for state, item in zip(states, replay) if item[1] is not None}
    samples = [(age, d, counts) for age, d, counts in age_samples(
        gp['epoch'], releases, lambda when: predicted.get(when, (math.inf,) * 3), manoeuvres) if math.isfinite(d)]
    check = {'positionKm': position_gap, 'velocityKmS': velocity_gap,
             'passes': position_gap <= SGP4_CONTROL_KM and velocity_gap <= SGP4_CONTROL_KM_S}
    return samples, check, problems


def amended_propagator(routes, control):
    """The app's SGP4 (Dart) for [amended_assessment]. A sample of every replay is compared with CSPICE
    evsgp4 within the Phase 16 limits; the worst gaps are kept in [control] and a failure blocks."""
    def propagate(gp, instants):
        offsets = [(when - gp['epoch']).total_seconds() for when in instants]
        try:
            replay = replay_sgp4(gp, offsets)
        except Refused as problem:
            raise ToolFailure(str(problem)) from None
        refuse(any(item[1] is None for item in replay), 'the app propagator gave no state at some instants')
        reference = routes.evsgp4(gp)
        for item in replay[:: max(1, len(replay) // 100)]:
            state = reference(item[0])
            control['positionKm'] = max(control['positionKm'], vector_norm([a - b for a, b in zip(item[1:4], state[:3])]))
            control['velocityKmS'] = max(control['velocityKmS'], vector_norm([a - b for a, b in zip(item[4:7], state[3:6])]))
            control['sampled'] += 1
        return [tuple(item[1:4]) for item in replay]
    return propagate


def compare(require_qualified=False, uncertainty=(None, None), cache=CACHE, allowed=None, tools=None):
    """Run the comparison and print one JSON verdict with no element, state or difference values.

    The verdict is the amended criterion of docs section 8. The section 3 NASA comparison is printed
    under legacyOemRule as a diagnostic; the secondary NASA check runs on fresh releases alone.
    """
    releases, sets, blockers = ([], [], []) if not (cache / 'manifest.json').is_file() \
        else held_evidence(cache, allowed or disposition)
    reasons = list(blockers)
    manoeuvres, manoeuvre_problems = manoeuvre_times(releases)
    bound = uncertainty if uncertainty[0] is not None else reference_uncertainty(releases)
    tools = tools if tools is not None else frame_tools()
    checks, evidence, secondary_evidence = {}, [], []
    amended = None
    if blockers:
        pass
    elif tools[0] is None:
        reasons.append(f'frame control and SGP4 replay not run: {tools[1]}')
    elif not releases or not sets:
        reasons.append('no element set or release is held')
    else:
        routes = FrameRoutes(tools[0])
        first = releases[0]['segments'][0]['start']
        gap = routes.control([first + datetime.timedelta(hours=6 * step) for step in range(60)])
        checks['frameRoutesAgreeKm'] = {'worst': gap, 'limit': FRAME_CONTROL_KM, 'passes': gap <= FRAME_CONTROL_KM}
        worst, tried = interpolation_error(releases, manoeuvres)
        checks['interpolation'] = {'withheldSamples': tried, 'worstKm': worst, 'limitKm': INTERPOLATION_KM,
                                   'passes': tried > 0 and worst <= INTERPOLATION_KM}
        if not checks['frameRoutesAgreeKm']['passes']:
            reasons.append('the two frame routes disagree beyond the control')
        if not checks['interpolation']['passes']:
            reasons.append('interpolation did not reproduce withheld native samples')
        control = {'positionKm': 0.0, 'velocityKmS': 0.0, 'sampled': 0}
        amended = amended_assessment(sets, manoeuvres, amended_propagator(routes, control))
        checks['sgp4VersusCspiceAmended'] = {**control, 'limitKm': SGP4_CONTROL_KM, 'limitKmS': SGP4_CONTROL_KM_S,
                                             'passes': control['positionKm'] <= SGP4_CONTROL_KM
                                             and control['velocityKmS'] <= SGP4_CONTROL_KM_S}
        if not checks['sgp4VersusCspiceAmended']['passes']:
            reasons.append('the app propagator disagrees with CSPICE evsgp4 beyond the control (amended replay)')
        fresh = fresh_releases(releases)
        for item in (item for item in sets if item['counts']):
            samples, arc, problems = replay_arc(item['gp'], releases, routes, manoeuvres)
            checks.setdefault('sgp4VersusCspice', []).append(arc)
            if not arc['passes']:
                reasons.append('the app propagator disagrees with CSPICE evsgp4 beyond the control')
            reasons.extend(problems)
            evidence.append((perigee_altitude_km(item['gp']['elements']), samples))
            if fresh:
                secondary, _, _ = replay_arc(item['gp'], fresh, routes, manoeuvres)
                secondary_evidence.append((perigee_altitude_km(item['gp']['elements']), secondary))
    reasons.extend(manoeuvre_problems)
    if amended is None:
        amended = amended_assessment([], manoeuvres, None)
    window = amended['amendedRule']['windowDays']
    secondary = secondary_check(secondary_evidence, window) if secondary_evidence else \
        {'status': 'not run', 'reason': 'no release created on or after the cutoff is held'}
    verdict_name, window_days, found = compose_verdict(amended, secondary, reasons)
    legacy = assess(evidence, bound, None, sum(item['counts'] for item in sets))
    verdict = {
        'verdict': verdict_name, 'windowDays': window_days, 'reasons': found,
        'windows': amended['amendedRule']['windows'],
        'uncertaintyKm': FRESH_SET_UNCERTAINTY_KM, 'uncertaintySource': FRESH_SET_UNCERTAINTY_SOURCE,
        'elementSetsHeld': len(sets), 'releasesHeld': len(releases), 'checks': checks,
        'manoeuvres': {'listed': len(manoeuvres), 'unreadable': len(manoeuvre_problems)},
        'amendedRule': amended['amendedRule'], 'diagnosticPairs': amended['diagnosticPairs'],
        'oemSecondary': secondary, 'legacyOemRule': legacy,
        'productionLimitEnabled': amended['productionLimitEnabled'],
        'nextDue': next_due(sets, releases, window_days is not None),
        'd02': 'owner decision needed before any enablement' if verdict_name == 'blocked' else None}
    print(json.dumps(verdict, indent=1))
    return exit_code(verdict, require_qualified)


def next_due(sets, releases, window_chosen=False):
    """Earliest hand-run capture times, derived from what is held.

    The next element capture is listed whenever no window is chosen: the last counted fetch plus the
    spacing, and never before the counting cutoff. The release is due 24 hours after the last one saved.
    """
    fetched = [item['fetched'] for item in sets if item['counts']]
    missing = max(MIN_ELEMENT_SETS - len(fetched), 0 if window_chosen else 1)
    first = max(max(fetched) + ELEMENT_SPACING, COUNTING_FROM) if fetched else None
    return {'elementSetsUtc': [zulu(first + ELEMENT_SPACING * step) for step in range(missing)] if first else [],
            'releaseUtc': [zulu(max(release['fetched'] for release in releases) + OEM_SPACING)] if releases else []}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest='command', required=True)
    commands.add_parser('self-test')
    commands.add_parser('capture').add_argument('--oem-only', action='store_true')
    commands.add_parser('inventory')
    verdict = commands.add_parser('compare')
    mode = verdict.add_mutually_exclusive_group(required=True)
    mode.add_argument('--report', action='store_true')
    mode.add_argument('--require-qualified', action='store_true')
    verdict.add_argument('--reference-uncertainty-km', type=float)
    verdict.add_argument('--uncertainty-source')
    args = parser.parse_args()
    if args.command == 'self-test':
        return self_test()
    if args.command == 'compare':
        if (args.reference_uncertainty_km is None) != (args.uncertainty_source is None):
            parser.error('--reference-uncertainty-km and --uncertainty-source go together')
        bound = (args.reference_uncertainty_km, args.uncertainty_source)
        try:
            return compare(args.require_qualified, bound)
        except (OSError, KeyError, ValueError, subprocess.SubprocessError) as problem:
            print(f'FAIL {problem}', file=sys.stderr)
            return 1
    try:
        if args.command == 'capture':
            wanted = ['oem'] if args.oem_only else ['gp', 'oem']
            for line in capture(CACHE, wanted, disposition, curl_get, lambda: datetime.datetime.now(UTC)):
                print(f'ok   {line}')
        else:
            print(json.dumps(inventory(CACHE, disposition), indent=1))
    except (OSError, KeyError, ValueError) as problem:
        print(f'FAIL {problem}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
