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
  compare    the age comparison. No result exists yet: it needs SGP4 states from
             the app's own propagator and a bound on the reference uncertainty.
             --report exits 0 for that pending verdict.
"""
import argparse
import csv
import datetime
import hashlib
import importlib.util
import json
import math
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
        'openGates': ['no bound on the reference uncertainty (U)',
                      'coverage does not yet exclude manoeuvres listed in a release',
                      'no comparison has been run'],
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

    capture_self_test(expect, refused)

    for failure in failures:
        print(f'FAIL {failure}', file=sys.stderr)
    if not failures:
        print(f'ok   {checks[0]} checks: synthetic arc accepted and scored; bad inputs refused')
    return 1 if failures else 0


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


def compare(report):
    """No real score exists yet; say what is missing rather than computing part of one."""
    print(json.dumps({'verdict': 'pending', 'windowDays': None, 'reasons': [
        'no SGP4 states from the app propagator are supplied (plan 17-07)',
        'reference uncertainty not bounded',
    ]}, indent=1))
    return 0 if report else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest='command', required=True)
    commands.add_parser('self-test')
    commands.add_parser('capture').add_argument('--oem-only', action='store_true')
    commands.add_parser('inventory')
    commands.add_parser('compare').add_argument('--report', action='store_true')
    args = parser.parse_args()
    if args.command == 'self-test':
        return self_test()
    if args.command == 'compare':
        return compare(args.report)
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
