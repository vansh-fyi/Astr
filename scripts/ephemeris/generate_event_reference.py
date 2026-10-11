"""Independent rise/set reference: the same event definitions searched on CSPICE
azlcpo altitudes (ITRF93 with measured Earth orientation, IERS UT1).

Definitions (docs/astronomy-replacement.md): geometric topocentric centre
altitude crosses -0.8333 deg (Sun), -34' minus the topocentric semidiameter
(Moon, radius 1737.4 km), -34' (planets). Sampling 10 min, bisection to 0.1 s.
Tolerances are fixed here, before the Dart comparison.
"""
import datetime as dt
import json
import math
import platform
import sys

import spiceypy as spice

from generate_topocentric_reference import LEAP, PINNED, URLS, dut1_table, sha

MOON_RADIUS_KM = 1737.4
REFRACTION = 34 / 60


def event_altitude(target, distance_km):
    if target == 10:
        return -(REFRACTION + 16 / 60)
    if target == 301:
        return -(REFRACTION + math.degrees(math.asin(MOON_RADIUS_KM / distance_km)))
    return -REFRACTION


def main(paths, out_path):
    for key, path in paths.items():
        if sha(path) != PINNED[key]:
            raise SystemExit(f'{key} hash mismatch: {path}')
    for key in ('kernel', 'lsk', 'pck', 'eop'):
        spice.furnsh(paths[key])
    dut1 = dut1_table(paths['finals'])
    radii = spice.bodvrd('EARTH', 'RADII', 3)[1]
    re, rp = float(radii[0]), float(radii[2])
    f = (re - rp) / re
    limits = {'eventSeconds': 5.0}
    sites = [('Greenwich', 51.4779, -0.0015, 46.0), ('Mauna Kea', 19.8207, -155.4681, 4205.0),
             ('Sydney', -33.8568, 151.2153, 58.0), ('Tromso', 69.6492, 18.9553, 100.0),
             ('Quito', -0.1807, -78.4678, 2850.0), ('Antimeridian', -16.5, 180.0, 0.0)]
    starts = ['2023-12-01T00:00:00', '2024-12-21T00:00:00', '2025-06-21T00:00:00']
    targets = [10, 301, 299, 5]
    windows = []
    for name, lat, lon, h in sites:
        obspos = spice.georec(math.radians(lon), math.radians(lat), h / 1000, re, f)
        for start in starts:
            et0 = spice.str2et(start)
            mjd = 51544.5 + (et0 - spice.deltet(et0, 'ET')) / 86400
            ut1 = dut1[math.floor(mjd)]
            leap = [s for d, s in LEAP if d <= start[:10]][-1]

            def residual(target, et):
                state, _ = spice.azlcpo('ELLIPSOID', str(target), et, 'CN+S', False, True,
                                        obspos, 'EARTH', 'ITRF93')
                return math.degrees(state[2]) - event_altitude(target, float(state[0]))

            for target in targets:
                events = []
                step = 600.0
                a = et0
                fa = residual(target, a)
                first = fa
                while a < et0 + 86400:
                    b = min(a + step, et0 + 86400)
                    fb = residual(target, b)
                    if (fa < 0) != (fb < 0):
                        lo, hi, flo = a, b, fa
                        while hi - lo > 0.1:
                            mid = (lo + hi) / 2
                            fm = residual(target, mid)
                            if (flo < 0) == (fm < 0):
                                lo, flo = mid, fm
                            else:
                                hi = mid
                        at = (lo + hi) / 2
                        utc = spice.et2utc(at, 'ISOC', 3) + 'Z'
                        events.append({'kind': 'rise' if fa < 0 else 'set', 'utc': utc})
                    a, fa = b, fb
                outcome = 'events' if events else ('alwaysAbove' if first >= 0 else 'alwaysBelow')
                windows.append({'site': name, 'latitude': lat, 'longitude': lon, 'heightMetres': h,
                                'startUtc': start + 'Z', 'target': target, 'ut1MinusUtc': ut1,
                                'utcTaiSeconds': leap, 'outcome': outcome, 'events': events})
    result = {'sources': {k: {'sha256': PINNED[k], 'url': URLS[k]} for k in PINNED},
              'reference': {'spiceypy': spice.__version__, 'toolkit': spice.tkvrsn('TOOLKIT'),
                            'altitude': 'azlcpo ELLIPSOID CN+S ITRF93', 'search': '10 min sampling, 0.1 s bisection',
                            'python': sys.version.split()[0], 'host': platform.platform()},
              'definitions': {'sun': -(REFRACTION + 16 / 60), 'pointSource': -REFRACTION,
                              'moon': '-(34 arcmin + asin(1737.4 km / topocentric distance))'},
              'ellipsoid': {'equatorialRadiusKm': re, 'flattening': f},
              'tolerance': limits, 'windows': windows}
    with open(out_path, 'w') as out:
        json.dump(result, out, indent=2)
        out.write('\n')


if __name__ == '__main__':
    keys = ['kernel', 'lsk', 'pck', 'eop', 'finals']
    if len(sys.argv) != 7:
        raise SystemExit('usage: generate_event_reference.py KERNEL LSK PCK EOP FINALS OUT')
    main(dict(zip(keys, sys.argv[1:6])), sys.argv[6])
