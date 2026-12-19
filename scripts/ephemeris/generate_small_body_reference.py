"""Independent references for comet and asteroid directions (CAT-07, plan 16-03).

Thresholds were predeclared in docs/small-body-qualification.md before any
comparison was made. Validation tooling only; nothing here ships in the app.

  public  CSPICE two-body states, and topocentric directions and rise/set of
          SYNTHETIC elements (conics, an SPK type 5 segment, azlcpo CN+S,
          ITRF93). Writes the committed fixture.
  fetch   One cached request each for the real cases, to JPL SBDB and Horizons,
          into data/reference-cache/small-bodies/. A file that is already there
          is never requested again. Any non-200 answer or provider error stops.
  local   Builds data/reference-cache/small-bodies/dataset.json from those
          files after checking their hashes. It is never committed.

Kernel inputs are the ones pinned in generate_topocentric_reference.py, read
from data/reference-cache/naif/ and assets/ephemeris/.
"""
import argparse
import datetime
import hashlib
import json
import math
import platform
import sys
import tempfile
import time
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / 'data/reference-cache'
LOCAL = CACHE / 'small-bodies'
MANIFEST = CACHE / 'manifest.json'
FIXTURE = ROOT / 'test/fixtures/ephemeris/small_body_conics_reference.json'
KERNELS = {
    'kernel': ROOT / 'assets/ephemeris/de442s.bsp',
    'lsk': CACHE / 'naif/naif0012.tls',
    'pck': CACHE / 'naif/pck00011.tpc',
    'eop': CACHE / 'naif/earth_620120_260806.bpc',
}
USER_AGENT = 'Astr/1.0.0 (https://github.com/vansh-fyi/Astr)'
SBDB = 'https://ssd-api.jpl.nasa.gov/sbdb.api'
HORIZONS = 'https://ssd.jpl.nasa.gov/api/horizons.api'

# DE440 Sun GM, km^3/s^2.
MU_SUN = 132712440041.27942
AU_KM = 149597870.7
JD_J2000 = 2451545.0
EVENT_ALTITUDE = -34 / 60
LIMITS = {'stateRelative': 1e-8, 'separationArcsec': 60.0, 'eventSeconds': 30.0}

SITES = {
    'Greenwich': {'latitude': 51.4779, 'longitude': -0.0015, 'heightMetres': 46.0, 'timeZone': 'Europe/London'},
    'Sydney': {'latitude': -33.8568, 'longitude': 151.2153, 'heightMetres': 58.0, 'timeZone': 'Australia/Sydney'},
}

# Synthetic orbits: heliocentric ecliptic J2000, q in au, angles in degrees.
TP = 2461000.5
SYNTHETIC = [
    {'name': 'elliptic', 'q': 1.3, 'e': 0.2, 'i': 12.0, 'om': 80.0, 'w': 73.0, 'tp': TP},
    {'name': 'eccentric', 'q': 0.6, 'e': 0.97, 'i': 55.0, 'om': 210.0, 'w': 135.0, 'tp': TP},
    {'name': 'near-parabolic-below', 'q': 0.9, 'e': 0.999999, 'i': 100.0, 'om': 20.0, 'w': 300.0, 'tp': TP},
    {'name': 'parabolic', 'q': 0.9, 'e': 1.0, 'i': 100.0, 'om': 20.0, 'w': 300.0, 'tp': TP},
    {'name': 'near-parabolic-above', 'q': 0.9, 'e': 1.000001, 'i': 100.0, 'om': 20.0, 'w': 300.0, 'tp': TP},
    {'name': 'hyperbolic', 'q': 1.5, 'e': 3.0, 'i': 165.0, 'om': 322.0, 'w': 128.0, 'tp': TP},
]
OFFSETS = [-400, -100, -30, -1, 0, 1, 30, 100, 400]
# (orbit, site, UTC day) for the topocentric and event comparison.
TOPOCENTRIC = [
    ('elliptic', 'Greenwich', '2025-11-26'),
    ('near-parabolic-below', 'Sydney', '2025-11-17'),
    ('near-parabolic-above', 'Sydney', '2025-11-17'),
    ('parabolic', 'Greenwich', '2025-11-22'),
    ('hyperbolic', 'Sydney', '2025-11-24'),
]

# Real cases. Elements are asked at the SBDB epoch, 2025-06-01 and 2026-02-01.
CASES = [
    {'id': 'vesta', 'class': 'asteroid', 'sbdb': '4', 'horizons': '4;', 'site': 'Greenwich'},
    {'id': 'eros', 'class': 'asteroid', 'sbdb': '433', 'horizons': '433;', 'site': 'Greenwich'},
    {'id': 'tempel2', 'class': 'comet', 'sbdb': '10P', 'horizons': 'DES=10P;CAP;NOFRAG', 'site': 'Greenwich'},
    {'id': 'encke', 'class': 'comet', 'sbdb': '2P', 'horizons': 'DES=2P;CAP;NOFRAG', 'site': 'Sydney'},
    {'id': 'lemmon', 'class': 'nearParabolic', 'sbdb': 'C/2025 A6', 'horizons': 'DES=C/2025 A6;', 'site': 'Sydney'},
    {'id': 'atlas2023', 'class': 'nearParabolic', 'sbdb': 'C/2023 A3', 'horizons': 'DES=C/2023 A3;',
     'site': 'Sydney'},
    {'id': '3i', 'class': 'hyperbolic', 'sbdb': 'C/2025 N1', 'horizons': 'DES=C/2025 N1;', 'site': 'Sydney'},
]
EXTRA_EPOCHS = [2460827.5, 2461072.5]
SAMPLE_OFFSETS = [0] + [s * d for d in (3, 7, 15, 30, 60, 90, 180, 365) for s in (-1, 1)]
SUPPORTED_JD = (2451545.0, 2461463.5)
# 2026-03-03, the local day of each site, as UTC bounds.
DAY = {'Greenwich': ('2026-03-03 00:00', '2026-03-04 00:00'), 'Sydney': ('2026-03-02 13:00', '2026-03-03 13:00')}
STRESS = {'id': 'duende', 'horizons': '367943;', 'site': 'Greenwich', 'epoch': 2456293.5,
          'times': ['2013-01-08 00:00', '2013-02-01 00:00', '2013-02-15 19:25', '2013-02-20 00:00',
                    '2013-03-15 00:00', '2013-04-15 00:00']}


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def julian(utc_text):
    at = datetime.datetime.strptime(utc_text, '%Y-%m-%d %H:%M').replace(tzinfo=datetime.timezone.utc)
    return JD_J2000 + (at - datetime.datetime(2000, 1, 1, 12, tzinfo=datetime.timezone.utc)).total_seconds() / 86400


def iso(jd):
    at = datetime.datetime(2000, 1, 1, 12, tzinfo=datetime.timezone.utc) + datetime.timedelta(days=jd - JD_J2000)
    at += datetime.timedelta(microseconds=500)
    return at.strftime('%Y-%m-%dT%H:%M:%S.') + f'{at.microsecond // 1000:03d}Z'


def record(path, url):
    manifest = json.loads(MANIFEST.read_text())
    manifest['files'][str(path.relative_to(CACHE))] = {
        'bytes': path.stat().st_size,
        'retrieved_utc': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
        'sha256': sha(path),
        'url': url,
    }
    MANIFEST.write_text(json.dumps(manifest, indent=2, sort_keys=True) + '\n')


def request(name, base, params):
    """One request, cached under [name]. Stops on any non-200 or provider error."""
    path = LOCAL / name
    if path.exists():
        return json.loads(path.read_text())
    url = base + '?' + urllib.parse.urlencode(params)
    call = urllib.request.Request(url, headers={'User-Agent': USER_AGENT})
    with urllib.request.urlopen(call, timeout=120) as response:
        if response.status != 200:
            raise SystemExit(f'{name}: HTTP {response.status}; stopped')
        body = response.read()
    data = json.loads(body)
    if 'error' in data or ('result' in data and '$$SOE' not in data['result']):
        raise SystemExit(f'{name}: provider answered without data; stopped\n{body[:2000].decode(errors="replace")}')
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(body)
    record(path, url)
    print(f'fetched {name} ({len(body)} bytes)')
    time.sleep(2)
    return data


def horizons(name, command, extra):
    params = {'format': 'json', 'COMMAND': f"'{command}'", 'OBJ_DATA': 'YES', 'MAKE_EPHEM': 'YES',
              'CSV_FORMAT': 'YES'}
    params.update(extra)
    return request(name, HORIZONS, params)


def observer(site, quantities):
    s = SITES[site]
    return {'EPHEM_TYPE': 'OBSERVER', 'CENTER': "'coord@399'", 'COORD_TYPE': 'GEODETIC',
            'SITE_COORD': f"'{s['longitude']},{s['latitude']},{s['heightMetres'] / 1000}'",
            'QUANTITIES': f"'{quantities}'", 'APPARENT': 'AIRLESS', 'ANG_FORMAT': 'DEG', 'EXTRA_PREC': 'YES',
            'CAL_FORMAT': 'JD'}


def elements(epochs):
    return {'EPHEM_TYPE': 'ELEMENTS', 'CENTER': "'500@10'", 'REF_PLANE': 'ECLIPTIC', 'REF_SYSTEM': 'ICRF',
            'OUT_UNITS': 'AU-D', 'TP_TYPE': 'ABSOLUTE', 'TLIST': ' '.join(f"'{jd}'" for jd in epochs),
            'TLIST_TYPE': 'JD'}


def sample_times(epochs):
    low, high = SUPPORTED_JD
    return sorted({jd for e in epochs for jd in (e + d for d in SAMPLE_OFFSETS) if low <= jd < high})


def sbdb_epoch(data):
    return float(data['orbit']['epoch'])


def fetch():
    for case in CASES:
        key = case['id']
        sbdb = request(f'{key}-sbdb.json', SBDB, {'sstr': case['sbdb'], 'full-prec': 'true', 'phys-par': 'true'})
        epochs = sorted({sbdb_epoch(sbdb), *EXTRA_EPOCHS})
        horizons(f'{key}-elements.json', case['horizons'], elements(epochs))
        times = sample_times(epochs)
        horizons(f'{key}-samples.json', case['horizons'],
                 {**observer(case['site'], '4,9,19,20'), 'TLIST': ' '.join(f"'{jd:.6f}'" for jd in times),
                  'TLIST_TYPE': 'JD'})
        start, stop = DAY[case['site']]
        horizons(f'{key}-day.json', case['horizons'],
                 {**observer(case['site'], '4'), 'START_TIME': f"'{start}'", 'STOP_TIME': f"'{stop}'",
                  'STEP_SIZE': "'1 m'"})
    horizons('duende-elements.json', STRESS['horizons'], elements([STRESS['epoch']]))
    horizons('duende-samples.json', STRESS['horizons'],
             {**observer(STRESS['site'], '4,9,19,20'),
              'TLIST': ' '.join(f"'{julian(t):.6f}'" for t in STRESS['times']), 'TLIST_TYPE': 'JD'})


def table(data):
    """The CSV block of a Horizons answer as dictionaries keyed by column name."""
    lines = data['result'].split('\n')
    start = lines.index('$$SOE')
    end = lines.index('$$EOE')
    header = next(line for line in reversed(lines[:start]) if ',' in line)
    names = [n.strip() for n in header.split(',')]
    rows = []
    for line in lines[start + 1:end]:
        fields = [c.strip() for c in line.split(',')]
        if '' not in names[:-1]:
            rows.append(dict(zip(names, fields)))
            continue
        # Observer tables put unnamed sun and moon flag columns after the date,
        # merged in some rows: values start at the first number after the date.
        first = next(i for i in range(1, len(fields)) if _is_number(fields[i]))
        rows.append(dict(zip([n for n in names if n], [fields[0], *fields[first:]])))
    return rows


def _is_number(text):
    try:
        float(text)
        return True
    except ValueError:
        return False


def number(row, *prefixes):
    for name, value in row.items():
        if name.startswith(prefixes):
            try:
                return float(value)
            except ValueError:
                return None
    return None


def parsed_elements(data):
    return [{'epochJdTdb': number(r, 'JDTDB'), 'q': number(r, 'QR'), 'e': number(r, 'EC'), 'i': number(r, 'IN'),
             'om': number(r, 'OM'), 'w': number(r, 'W'), 'tp': number(r, 'Tp')} for r in table(data)]


def parsed_samples(data):
    return [{'utc': iso(number(r, 'Date_')), 'azimuthDegrees': number(r, 'Azi'),
             'altitudeDegrees': number(r, 'Elev'), 'magnitude': number(r, 'APmag', 'T-mag'),
             'heliocentricAu': number(r, 'r'), 'rangeAu': number(r, 'delta')} for r in table(data)]


def crossings(samples):
    found = []
    for a, b in zip(samples, samples[1:]):
        before, after = a[1] - EVENT_ALTITUDE, b[1] - EVENT_ALTITUDE
        if (before < 0) != (after < 0):
            jd = a[0] + (b[0] - a[0]) * before / (before - after)
            found.append({'kind': 'rise' if before < 0 else 'set', 'utc': iso(jd)})
    return found


def parsed_day(data):
    samples = [(number(r, 'Date_'), number(r, 'Elev')) for r in table(data)]
    return {'startUtc': iso(samples[0][0]), 'endUtc': iso(samples[-1][0]), 'samples': len(samples),
            'events': crossings(samples), 'minimumAltitude': min(s[1] for s in samples),
            'maximumAltitude': max(s[1] for s in samples)}


def checked(name, inputs):
    path = LOCAL / name
    entry = json.loads(MANIFEST.read_text())['files'][str(path.relative_to(CACHE))]
    if sha(path) != entry['sha256']:
        raise SystemExit(f'{name}: hash differs from the manifest')
    inputs[name] = {k: entry[k] for k in ('sha256', 'url', 'retrieved_utc')}
    return json.loads(path.read_text())


def solution(data):
    for line in data['result'].split('\n'):
        if 'JPL#' in line or 'Soln.date' in line:
            yield ' '.join(line.split())


def local():
    inputs, cases, versions = {}, [], {}
    for case in CASES:
        key = case['id']
        sbdb = checked(f'{key}-sbdb.json', inputs)
        raw = {part: checked(f'{key}-{part}.json', inputs) for part in ('elements', 'samples', 'day')}
        versions['sbdb'] = sbdb['signature']['version']
        versions['horizons'] = raw['samples']['signature']['version']
        orbit = sbdb['orbit']
        values = {e['name']: float(e['value']) for e in orbit['elements'] if e['value'] is not None}
        physical = {p['name']: float(p['value']) for p in sbdb.get('phys_par', [])
                    if p['name'] in ('H', 'G', 'M1', 'K1')}
        code = orbit.get('condition_code')
        arc = orbit.get('data_arc')
        cases.append({
            'id': key, 'class': case['class'], 'site': case['site'], **SITES[case['site']],
            'sbdb': {
                'orbitId': orbit['orbit_id'], 'epochJdTdb': float(orbit['epoch']), 'kind': sbdb['object']['kind'],
                'conditionCode': None if code is None else int(code),
                'dataArcDays': None if arc is None else int(arc),
                'nonGravitational': [p['name'] for p in orbit.get('model_pars', [])],
                'q': values['q'], 'e': values['e'], 'i': values['i'], 'om': values['om'], 'w': values['w'],
                'tp': values['tp'], **physical,
            },
            'horizonsSolution': sorted(set(solution(raw['samples']))),
            'elements': parsed_elements(raw['elements']),
            'samples': parsed_samples(raw['samples']),
            'day': parsed_day(raw['day']),
        })
    stress_elements = checked('duende-elements.json', inputs)
    stress_samples = checked('duende-samples.json', inputs)
    stress = {'id': STRESS['id'], 'site': STRESS['site'], **SITES[STRESS['site']],
              'elements': parsed_elements(stress_elements), 'samples': parsed_samples(stress_samples)}
    out = LOCAL / 'dataset.json'
    out.write_text(json.dumps({'precision': 'Horizons EXTRA_PREC degrees; events interpolated from 1 min samples',
                               'versions': versions, 'inputs': inputs, 'cases': cases, 'stress': stress},
                              indent=1) + '\n')
    print(f'wrote {out.relative_to(ROOT)}; versions {versions}')


def public():
    import numpy as np
    import spiceypy as spice

    from generate_topocentric_reference import LEAP, PINNED, URLS

    for key, path in KERNELS.items():
        if sha(path) != PINNED[key]:
            raise SystemExit(f'{key} hash mismatch: {path}')
        spice.furnsh(str(path))
    radii = spice.bodvrd('EARTH', 'RADII', 3)[1]
    re, rp = float(radii[0]), float(radii[2])
    f = (re - rp) / re

    def et_of(jd_tdb):
        return (jd_tdb - JD_J2000) * 86400

    def state(orbit, et):
        d = math.radians
        elts = [orbit['q'] * AU_KM, orbit['e'], d(orbit['i']), d(orbit['om']), d(orbit['w']), 0.0,
                et_of(orbit['tp']), MU_SUN]
        ecliptic = np.array(spice.conics(elts, et))
        return np.array(spice.sxform('ECLIPJ2000', 'J2000', et)) @ ecliptic

    states = []
    for orbit in SYNTHETIC:
        offsets = OFFSETS + ([5000] if orbit['e'] < 0.5 else [])
        for days in offsets:
            s = state(orbit, et_of(orbit['tp'] + days))
            states.append({'orbit': orbit['name'], 'daysFromPerihelion': days,
                           'positionKm': [float(v) for v in s[:3]], 'velocityKmPerSecond': [float(v) for v in s[3:]]})

    topocentric = []
    with tempfile.TemporaryDirectory() as folder:
        spk = str(Path(folder) / 'synthetic.bsp')
        handle = spice.spkopn(spk, 'astr-synthetic', 0)
        ids = {}
        for index, orbit in enumerate(SYNTHETIC):
            ids[orbit['name']] = 2999001 + index
            at = et_of(orbit['tp'])
            span = 500 * 86400
            spice.spkw05(handle, ids[orbit['name']], 10, 'J2000', at - span, at + span, orbit['name'], MU_SUN, 1,
                         np.array([state(orbit, at)]), np.array([at]))
        spice.spkcls(handle)
        spice.furnsh(spk)
        for name, site_name, day in TOPOCENTRIC:
            site = SITES[site_name]
            obspos = spice.georec(math.radians(site['longitude']), math.radians(site['latitude']),
                                  site['heightMetres'] / 1000, re, f)

            def look(et):
                value, _ = spice.azlcpo('ELLIPSOID', str(ids[name]), et, 'CN+S', False, True, obspos, 'EARTH',
                                        'ITRF93')
                return math.degrees(value[1]), math.degrees(value[2])

            start = spice.str2et(day + 'T00:00:00')
            events = []
            previous = look(start)[1] - EVENT_ALTITUDE
            highest, lowest = previous, previous
            for minute in range(1, 1441):
                current = look(start + 60 * minute)[1] - EVENT_ALTITUDE
                highest, lowest = max(highest, current), min(lowest, current)
                if (current < 0) != (previous < 0):
                    low, high = start + 60 * (minute - 1), start + 60 * minute
                    while high - low > 0.01:
                        middle = (low + high) / 2
                        if (look(middle)[1] - EVENT_ALTITUDE < 0) == (previous < 0):
                            low = middle
                        else:
                            high = middle
                    events.append({'kind': 'rise' if previous < 0 else 'set',
                                   'utc': spice.et2utc((low + high) / 2, 'ISOC', 3) + 'Z'})
                previous = current
            samples = []
            for hour in (0, 6, 12, 18):
                azimuth, altitude = look(spice.str2et(f'{day}T{hour:02d}:00:00'))
                samples.append({'utc': f'{day}T{hour:02d}:00:00Z', 'azimuthDegrees': azimuth,
                                'altitudeDegrees': altitude})
            assert [d for d, _ in LEAP if d <= day][-1] == '2017-01-01'
            topocentric.append({'orbit': name, 'site': site_name, **site, 'day': day, 'samples': samples,
                                'events': events, 'minimumAltitude': lowest + EVENT_ALTITUDE,
                                'maximumAltitude': highest + EVENT_ALTITUDE})

    FIXTURE.write_text(json.dumps({
        'scope': 'Algorithm only: synthetic orbits. It sets no product limit and says nothing about a real object.',
        'sources': {k: {'sha256': PINNED[k], 'url': URLS[k]} for k in KERNELS},
        'reference': {'spiceypy': spice.__version__, 'toolkit': spice.tkvrsn('TOOLKIT'),
                      'method': 'conics in ECLIPJ2000; SPK type 5 and azlcpo ELLIPSOID, CN+S, ITRF93; '
                                '-34 arcmin crossings bisected to 0.01 s',
                      'python': sys.version.split()[0], 'host': platform.platform()},
        'muSunKm3PerSecond2': MU_SUN, 'tolerance': LIMITS, 'orbits': SYNTHETIC, 'states': states,
        'topocentric': topocentric,
    }, indent=1) + '\n')
    print(f'wrote {FIXTURE.relative_to(ROOT)}: {len(states)} states, {len(topocentric)} days')


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('mode', choices=['public', 'fetch', 'local'])
    mode = parser.parse_args().mode
    {'public': public, 'fetch': fetch, 'local': local}[mode]()


if __name__ == '__main__':
    main()
