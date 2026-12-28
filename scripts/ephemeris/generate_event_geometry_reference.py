"""Generate an independent CSPICE reference for planet oppositions.

The reference is Earth-centred and light-time corrected only (no stellar
aberration), on the same unmodified DE442s the app reads. Ecliptic longitudes
are taken in ECLIPJ2000: the difference of two longitudes does not depend on
the equinox, so it is the quantity the app scans in the ecliptic of date.

No user or device coordinate exists here: every request is geocentric.
"""

import argparse
import json
import math
from pathlib import Path
import platform

import numpy as np
import spiceypy as spice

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


def wrap180(degrees):
    wrapped = degrees % 360.0
    return wrapped - 360.0 if wrapped > 180.0 else wrapped


def longitude(target, et):
    """Geocentric light-time corrected ECLIPJ2000 longitude of the target, degrees."""
    state, _ = spice.spkezr(str(target), et, 'ECLIPJ2000', 'LT', 'EARTH')
    return math.degrees(math.atan2(state[1], state[0]))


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


def build():
    start, end = (spice.str2et(value + 'Z') for value in SPAN)
    return {'oppositions': oppositions(start, end)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ('kernel', 'lsk', 'pck'):
        parser.add_argument(key, type=Path)
    parser.add_argument('output', type=Path)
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
        'targets': {name: target for name, target in OUTER},
        **build(),
    }
    args.output.write_text(json.dumps(fixture, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
