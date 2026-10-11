"""Independent topocentric reference for Astr's sky-position chain.

CSPICE azlcpo (CN+S, ITRF93 with reconstructed Earth orientation, ellipsoid
local frame) against the Dart chain (IAU 2006/2000B, no polar motion).
UT1-UTC comes from IERS finals2000A. Tolerances are fixed here, before the
Dart comparison. Validation dependency only; nothing here ships in the app.
"""
import hashlib
import json
import math
import platform
import sys

import spiceypy as spice

PINNED = {
    'kernel': '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c',
    'lsk': '678e32bdb5a744117a467cd9601cd6b373f0e9bc9bbde1371d5eee39600a039b',
    'pck': '3dff7b1dbeceaa01f25467767d3fa25816051c85d162d1edf04acb310ee28bb1',
    'eop': '652b02c0b3a5a283d393497f7f96e1fe4aa47ee6dcc035a089eb9e6b5df86643',
    'finals': '0baf00f67a39ab362a3e4f07d2a1f084842178523f56bcf5a861e7ac084d411a',
}
URLS = {
    'kernel': 'https://naif.jpl.nasa.gov/pub/naif/generic_kernels/spk/planets/de442s.bsp',
    'lsk': 'https://naif.jpl.nasa.gov/pub/naif/generic_kernels/lsk/naif0012.tls',
    'pck': 'https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/pck00011.tpc',
    'eop': 'https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/earth_620120_260806.bpc',
    'finals': 'https://datacenter.iers.org/data/9/finals2000A.all',
}
LEAP = [('1999-01-01', 32), ('2006-01-01', 33), ('2009-01-01', 34), ('2012-07-01', 35),
        ('2015-07-01', 36), ('2017-01-01', 37)]


def sha(path):
    return hashlib.sha256(open(path, 'rb').read()).hexdigest()


def dut1_table(path):
    table = {}
    for line in open(path):
        if len(line) < 68 or not line[58:68].strip():
            continue
        table[float(line[7:15])] = float(line[58:68])
    return table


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
    limits = {'realUt1SeparationArcsec': 1.0, 'policyUt1SeparationArcsec': 20.0, 'distanceKm': 0.05}
    sites = [('Greenwich', 51.4779, -0.0015, 46.0), ('Mauna Kea', 19.8207, -155.4681, 4205.0),
             ('Sydney', -33.8568, 151.2153, 58.0), ('Tromso', 69.6492, 18.9553, 100.0),
             ('Quito', -0.1807, -78.4678, 2850.0), ('Antimeridian', -16.5, 180.0, 0.0)]
    epochs = ['2005-03-20T21:00:00', '2012-06-30T23:00:00', '2017-08-21T18:25:00',
              '2023-12-01T04:30:00', '2026-07-15T12:00:00']
    targets = [10, 301, 199, 299, 5, 6]
    cases = []
    for name, lat, lon, h in sites:
        obspos = spice.georec(math.radians(lon), math.radians(lat), h / 1000, re, f)
        for utc in epochs:
            et = spice.str2et(utc)
            day = utc[:10]
            leap = [s for d, s in LEAP if d <= day][-1]
            start = [d for d, s in LEAP if d <= day][-1]
            later = [d for d, s in LEAP if d > day]
            # UTC seconds since J2000 noon, then MJD (J2000 noon is MJD 51544.5).
            mjd = 51544.5 + (et - spice.deltet(et, 'ET')) / 86400
            m0 = math.floor(mjd)
            frac = mjd - m0
            step = dut1[m0 + 1] - dut1[m0]
            if abs(step) > 0.5:  # a leap second between the two daily values
                step -= math.copysign(1.0, step)
            ut1 = dut1[m0] + step * frac
            for target in targets:
                state, lt = spice.azlcpo('ELLIPSOID', str(target), et, 'CN+S', False, True,
                                         obspos, 'EARTH', 'ITRF93')
                cases.append({'site': name, 'latitude': lat, 'longitude': lon, 'heightMetres': h,
                              'utc': utc + 'Z', 'target': target,
                              'utcTai': {'seconds': leap, 'start': start + 'T00:00:00Z',
                                         'end': (later[0] if later else '2027-01-01') + 'T00:00:00Z'},
                              'ut1MinusUtc': ut1,
                              'azimuthDegrees': math.degrees(state[1]),
                              'altitudeDegrees': math.degrees(state[2]),
                              'distanceKm': float(state[0]), 'lightTimeSeconds': float(lt)})
    result = {'sources': {k: {'sha256': PINNED[k], 'url': URLS[k]} for k in PINNED},
              'reference': {'spiceypy': spice.__version__, 'toolkit': spice.tkvrsn('TOOLKIT'),
                            'method': "azlcpo ELLIPSOID, CN+S, ITRF93, azimuth clockwise from north",
                            'python': sys.version.split()[0], 'host': platform.platform()},
              'ellipsoid': {'equatorialRadiusKm': re, 'flattening': f},
              'tolerance': limits, 'cases': cases}
    with open(out_path, 'w') as out:
        json.dump(result, out, indent=2)
        out.write('\n')


if __name__ == '__main__':
    keys = ['kernel', 'lsk', 'pck', 'eop', 'finals']
    if len(sys.argv) != 7:
        raise SystemExit('usage: generate_topocentric_reference.py KERNEL LSK PCK EOP FINALS OUT')
    main(dict(zip(keys, sys.argv[1:6])), sys.argv[6])
