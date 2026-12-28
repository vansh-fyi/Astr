"""Generate an independent reference for planet oppositions and greatest elongations.

The reference is CSPICE, Earth-centred and light-time corrected only (no
stellar aberration), on the same unmodified DE442s the app reads. Ecliptic
longitudes are taken in ECLIPJ2000: the difference of two longitudes does not
depend on the equinox, so it is the quantity the app scans in the ecliptic of
date. Elongation maxima come from the CSPICE geometry finder `gfsep`.

A spot check against JPL Horizons follows, whose apparent-place convention
(annual aberration) differs from the light-time-only one. It is a different
convention, not a second implementation of the same model, and it has its own
declared tolerance. When a request fails or the columns are absent the spot
check is recorded as not run and the generator still succeeds.

No user or device coordinate exists here: every CSPICE call and every Horizons
request is geocentric (`500@399`), for a fixed planet and the Sun.
"""

import argparse
from datetime import datetime, timedelta, timezone
import hashlib
import json
import math
from pathlib import Path
import platform
import urllib.error
import urllib.parse
import urllib.request

import numpy as np
import spiceypy as spice
from spiceypy.utils.support_types import SPICEDOUBLE_CELL

from generate_phase11_topocentric_reference import (
    EXPECTED_TOOLKIT, SOURCES, require_pinned,
)


# Declared before any comparison is made, and written into the output first.
LIMITS = {
    'oppositionLikeForLikeSeconds': 60.0,
    'elongationLikeForLikeSeconds': 120.0,
    'publishedConventionSeconds': 1800.0,
    'referenceRefinementSeconds': 0.1,
    'declaredBeforeComparison': True,
}
SPAN = ('2026-01-01T00:00:00', '2028-12-31T23:59:59')
SAMPLE_SECONDS = 3600.0
# Planet name and the NAIF target (a system barycentre) DE442s holds for it.
OUTER = (('Mars', 4), ('Jupiter', 5), ('Saturn', 6), ('Uranus', 7), ('Neptune', 8), ('Pluto', 9))
SUN = 10
# Mercury and Venus use their planet centres, which DE442s holds (NAIF 199, 299).
INNER = (('Mercury', 199), ('Venus', 299))
HORIZONS_URL = 'https://ssd.jpl.nasa.gov/api/horizons.api'
# Horizons ids: planet centres (Mars to Pluto differ from the barycentres the
# app uses by under 0.12 arcsec) and the Sun.
HORIZONS_IDS = {
    'Mercury': '199', 'Venus': '299', 'Mars': '499', 'Jupiter': '599',
    'Saturn': '699', 'Uranus': '799', 'Neptune': '899', 'Pluto': '999', 'Sun': '10',
}
# Which events are spot checked: the first Mars and Jupiter oppositions, the
# first Mercury and Venus elongations, in the reference's own order.
SPOT_OPPOSITION_PLANETS = ('Mars', 'Jupiter')
SPOT_ELONGATION_PLANETS = ('Mercury', 'Venus')
SPOT_STEP_MINUTES = 10
SPOT_WINDOW_HOURS = {'opposition': 3, 'elongation': 12}


def wrap180(degrees):
    wrapped = degrees % 360.0
    return wrapped - 360.0 if wrapped > 180.0 else wrapped


def longitude(target, et):
    """Geocentric light-time corrected ECLIPJ2000 longitude of the target, degrees."""
    state, _ = spice.spkezr(str(target), et, 'ECLIPJ2000', 'LT', 'EARTH')
    return math.degrees(math.atan2(state[1], state[0]))


def lonlat(target, et):
    """Geocentric light-time corrected ECLIPJ2000 longitude and latitude, degrees."""
    state, _ = spice.spkezr(str(target), et, 'ECLIPJ2000', 'LT', 'EARTH')
    return (math.degrees(math.atan2(state[1], state[0])),
            math.degrees(math.asin(state[2] / float(np.linalg.norm(state[:3])))))


def utc(et):
    return spice.et2utc(et, 'ISOC', 3) + 'Z'


def bisect(func, left, right):
    """Root of func in [left, right] by bisection to the declared refinement."""
    f_left = func(left)
    while right - left > LIMITS['referenceRefinementSeconds']:
        middle = (left + right) / 2
        f_middle = func(middle)
        if (f_middle < 0) == (f_left < 0):
            left, f_left = middle, f_middle
        else:
            right = middle
    return (left + right) / 2


def oppositions(start, end):
    """Every instant the planet minus Sun longitude reaches 180 degrees."""
    events = []
    for name, target in OUTER:
        def residual(et, target=target):
            return wrap180(longitude(target, et) - longitude(SUN, et) - 180.0)

        steps = math.ceil((end - start) / SAMPLE_SECONDS)
        previous_et, previous = start, residual(start)
        for i in range(1, steps + 1):
            et = min(start + i * SAMPLE_SECONDS, end)
            value = residual(et)
            # A real crossing moves less than 90 degrees; the wrap jump is 360.
            if (previous < 0) != (value < 0) and abs(previous) < 90 and abs(value) < 90:
                events.append({'planet': name, 'utc': utc(bisect(residual, previous_et, et))})
            previous_et, previous = et, value
    return sorted(events, key=lambda event: event['utc'])


def separation(target, et):
    """Angle between the Sun and the target as seen from Earth (LT), degrees."""
    sun, _ = spice.spkezr(str(SUN), et, 'J2000', 'LT', 'EARTH')
    body, _ = spice.spkezr(str(target), et, 'J2000', 'LT', 'EARTH')
    return math.degrees(spice.vsep(sun[:3], body[:3]))


def elongations(start, end):
    """Every local maximum of the Sun-planet separation, by CSPICE gfsep."""
    events = []
    for name, target in INNER:
        confine = SPICEDOUBLE_CELL(2)
        spice.wninsd(start, end, confine)
        result = spice.gfsep(str(SUN), 'POINT', ' ', str(target), 'POINT', ' ', 'LT', 'EARTH',
                             'LOCMAX', 0.0, 0.0, 86400.0, 1000, confine, SPICEDOUBLE_CELL(2000))
        for i in range(spice.wncard(result)):
            et, _ = spice.wnfetd(result, i)
            peak = separation(target, et)
            # A maximum on the edge of the search window would be a boundary artefact.
            if not (separation(target, et - 3600) < peak > separation(target, et + 3600)):
                raise SystemExit(f'gfsep result is not a local maximum: {name} {utc(et)}')
            east = wrap180(longitude(target, et) - longitude(SUN, et)) > 0
            events.append({
                'planet': name, 'side': 'eastern' if east else 'western',
                'utc': utc(et), 'separationDegrees': round(peak, 6),
            })
    return sorted(events, key=lambda event: event['utc'])


def parse_utc(value):
    return datetime.fromisoformat(value.replace('Z', '+00:00'))


def horizons_series(planet, event_utc, window_hours):
    """Geocentric apparent ecliptic longitude and latitude of the planet and the Sun."""
    centre = parse_utc(event_utc).replace(tzinfo=timezone.utc)
    start = (centre - timedelta(hours=window_hours)).replace(second=0, microsecond=0)
    stop = (centre + timedelta(hours=window_hours)).replace(second=0, microsecond=0)
    out = {}
    for label, command in (('planet', HORIZONS_IDS[planet]), ('sun', HORIZONS_IDS['Sun'])):
        query = {
            'format': 'json', 'COMMAND': f"'{command}'", 'OBJ_DATA': "'NO'", 'MAKE_EPHEM': "'YES'",
            'EPHEM_TYPE': "'OBSERVER'", 'CENTER': "'500@399'",
            'START_TIME': f"'{start:%Y-%m-%d %H:%M}'", 'STOP_TIME': f"'{stop:%Y-%m-%d %H:%M}'",
            'STEP_SIZE': f"'{SPOT_STEP_MINUTES} m'", 'QUANTITIES': "'31'", 'ANG_FORMAT': "'DEG'",
            'CSV_FORMAT': "'YES'", 'TIME_DIGITS': "'MINUTES'",
        }
        url = HORIZONS_URL + '?' + urllib.parse.urlencode(query)
        request = urllib.request.Request(url, headers={'User-Agent': 'reference-generator'})
        with urllib.request.urlopen(request, timeout=60) as response:
            body = response.read()
        text = json.loads(body)['result']
        if '$$SOE' not in text or 'ObsEcLon' not in text:
            raise ValueError('Horizons response has no ObsEcLon rows: ' + text[:200].replace('\n', ' '))
        block = text.split('$$SOE')[1].split('$$EOE')[0].strip('\n')
        rows = []
        for line in block.splitlines():
            fields = [field.strip() for field in line.split(',')]
            when = datetime.strptime(fields[0], '%Y-%b-%d %H:%M').replace(tzinfo=timezone.utc)
            rows.append((when, float(fields[3]), float(fields[4])))
        out[label] = {
            'rows': rows, 'url': url,
            'retrievedUtc': datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
            'bytes': len(body), 'responseSha256': hashlib.sha256(body).hexdigest(),
            'dataBlockSha256': hashlib.sha256(block.encode('utf-8')).hexdigest(),
        }
    return out


def spherical_separation(lon1, lat1, lon2, lat2):
    a1, b1, a2, b2 = (np.radians(v) for v in (lon1, lat1, lon2, lat2))
    cosine = np.sin(b1) * np.sin(b2) + np.cos(b1) * np.cos(b2) * np.cos(a1 - a2)
    return np.degrees(np.arccos(np.clip(cosine, -1, 1)))


def estimate(kind, hours, planet_lon, planet_lat, sun_lon, sun_lat):
    """The event time, in hours from the window centre, from a quadratic fit."""
    if kind == 'opposition':
        y = np.array([wrap180(a - b - 180.0) for a, b in zip(planet_lon, sun_lon)])
        a, b, c = np.polyfit(hours, y, 2)
        roots = [r.real for r in np.roots([a, b, c]) if abs(r.imag) < 1e-9]
        return min(roots, key=abs)
    y = spherical_separation(np.array(planet_lon), np.array(planet_lat), np.array(sun_lon), np.array(sun_lat))
    a, b, _ = np.polyfit(hours, y, 2)
    if a >= 0:
        raise ValueError('the separation fit has no maximum')
    return -b / (2 * a)


def spot_check_event(kind, planet, reference_utc):
    centre = parse_utc(reference_utc).replace(tzinfo=timezone.utc)
    series = horizons_series(planet, reference_utc, SPOT_WINDOW_HOURS[kind])
    rows_p, rows_s = series['planet']['rows'], series['sun']['rows']
    if [r[0] for r in rows_p] != [r[0] for r in rows_s] or len(rows_p) < 10:
        raise ValueError('Horizons planet and Sun rows do not share their times')
    hours = [(r[0] - centre).total_seconds() / 3600 for r in rows_p]
    horizons_hours = estimate(kind, hours, [r[1] for r in rows_p], [r[2] for r in rows_p],
                              [r[1] for r in rows_s], [r[2] for r in rows_s])
    # The same estimator on CSPICE samples at the same instants separates the
    # estimator's own error from the convention difference.
    target = dict(OUTER + INNER)[planet]
    ets = [spice.str2et(r[0].strftime('%Y-%m-%dT%H:%M:%SZ')) for r in rows_p]
    spice_p = [lonlat(target, et) for et in ets]
    spice_s = [lonlat(SUN, et) for et in ets]
    spice_hours = estimate(kind, hours, [v[0] for v in spice_p], [v[1] for v in spice_p],
                           [v[0] for v in spice_s], [v[1] for v in spice_s])
    return {
        'status': 'run', 'type': kind, 'planet': planet, 'referenceUtc': reference_utc,
        'windowHours': SPOT_WINDOW_HOURS[kind], 'stepMinutes': SPOT_STEP_MINUTES, 'rows': len(rows_p),
        'horizonsEstimateOffsetSeconds': round(horizons_hours * 3600, 1) + 0.0,
        'cspiceEstimatorOffsetSeconds': round(spice_hours * 3600, 1) + 0.0,
        'horizonsMinusCspiceSeconds': round((horizons_hours - spice_hours) * 3600, 1) + 0.0,
        'requests': [{key: value for key, value in series[label].items() if key != 'rows'}
                     for label in ('planet', 'sun')],
    }


def spot_check(opposition_events, elongation_events, enabled):
    """Two events of each type against Horizons; never fails the generator."""
    plan = [('opposition', next(e for e in opposition_events if e['planet'] == planet))
            for planet in SPOT_OPPOSITION_PLANETS]
    plan += [('elongation', next(e for e in elongation_events if e['planet'] == planet))
             for planet in SPOT_ELONGATION_PLANETS]
    results = []
    for kind, event in plan:
        if not enabled:
            results.append({'status': 'not run', 'type': kind, 'planet': event['planet'],
                            'referenceUtc': event['utc'], 'reason': 'spot check disabled with --no-spot-check'})
            continue
        try:
            results.append(spot_check_event(kind, event['planet'], event['utc']))
        except (urllib.error.URLError, OSError, ValueError, KeyError, IndexError, json.JSONDecodeError) as error:
            results.append({'status': 'not run', 'type': kind, 'planet': event['planet'],
                            'referenceUtc': event['utc'], 'reason': f'{type(error).__name__}: {error}'})
    return {
        'source': HORIZONS_URL,
        'convention': ('apparent geocentric ecliptic longitude and latitude (Horizons quantity 31), which '
                       'includes annual aberration; the reference is light-time only'),
        'limitSeconds': LIMITS['publishedConventionSeconds'],
        'events': results,
    }


def build(spot_check_enabled):
    start, end = (spice.str2et(value + 'Z') for value in SPAN)
    opposition_events = oppositions(start, end)
    elongation_events = elongations(start, end)
    return {
        'oppositions': opposition_events,
        'elongations': elongation_events,
        'horizonsSpotCheck': spot_check(opposition_events, elongation_events, spot_check_enabled),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ('kernel', 'lsk', 'pck'):
        parser.add_argument(key, type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--no-spot-check', action='store_true', help='skip the Horizons spot check (no network)')
    args = parser.parse_args()
    toolkit = (spice.__version__, spice.tkvrsn('TOOLKIT'))
    if toolkit != EXPECTED_TOOLKIT:
        raise SystemExit(f'unexpected reference toolkit: {toolkit}')
    for key in ('kernel', 'lsk', 'pck'):
        require_pinned(SOURCES[key], getattr(args, key))
        spice.furnsh(str(getattr(args, key)))
    fixture = {
        'schema': 'astr-events-geometry-reference-1',
        'limits': LIMITS,
        'reference': {
            'toolkit': EXPECTED_TOOLKIT[1], 'spiceypy': EXPECTED_TOOLKIT[0],
            'python': platform.python_version(), 'numpy': np.__version__,
            'model': ('CSPICE spkezr, observer EARTH, light-time-only correction (LT), frame ECLIPJ2000, '
                      'Earth-centred; no stellar aberration, no site, no coordinate'),
            'span': {'startUtc': SPAN[0] + 'Z', 'endUtc': SPAN[1] + 'Z'},
            'elongationSearch': ('CSPICE gfsep, Sun and planet as POINT targets, observer EARTH, LT, relation LOCMAX, '
                                 'one-day step; each maximum checked against the separation an hour either side; '
                                 'eastern when planet minus Sun ECLIPJ2000 longitude is positive'),
            'oppositionSearch': (f'hourly samples of the wrapped planet-minus-Sun longitude minus 180 degrees, '
                                 f'sign changes bisected to {LIMITS["referenceRefinementSeconds"]} s'),
        },
        'kernels': {
            key: {
                'name': SOURCES[key]['url'].rsplit('/', 1)[1], 'url': SOURCES[key]['url'],
                'bytes': SOURCES[key]['bytes'], 'sha256': SOURCES[key]['sha256'],
            }
            for key in ('kernel', 'lsk', 'pck')
        },
        'targets': {name: target for name, target in OUTER + INNER},
        **build(not args.no_spot_check),
    }
    args.output.write_text(json.dumps(fixture, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
