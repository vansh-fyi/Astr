"""Independent reference for fixed directions (stars): CSPICE ITRF93 orientation
with measured Earth orientation, observer state from DE442s plus the rotating
site, and CSPICE stelab, then the local ellipsoid horizon. Catalogue J2000
positions are used as given (no proper motion or parallax), as in the app.
Tolerances are fixed here, before the Dart comparison.
"""
import json
import math
import platform
import sys

import numpy as np
import spiceypy as spice

from generate_topocentric_reference import LEAP, PINNED, URLS, dut1_table, sha

STARS = [('Sirius', 101.287155, -16.716116), ('Vega', 279.234735, 38.783689),
         ('Polaris', 37.954561, 89.264109), ('Betelgeuse', 88.792939, 7.407064),
         ('Canopus', 95.987958, -52.695661), ('Acrux', 186.649563, -63.099093)]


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
    limits = {'realUt1SeparationArcsec': 1.0, 'policyUt1SeparationArcsec': 20.0}
    sites = [('Greenwich', 51.4779, -0.0015, 46.0), ('Mauna Kea', 19.8207, -155.4681, 4205.0),
             ('Sydney', -33.8568, 151.2153, 58.0), ('Tromso', 69.6492, 18.9553, 100.0)]
    epochs = ['2005-03-20T21:00:00', '2017-08-21T18:25:00', '2026-07-15T12:00:00']
    cases = []
    for name, lat, lon, h in sites:
        site = np.array(spice.georec(math.radians(lon), math.radians(lat), h / 1000, re, f))
        for utc in epochs:
            et = spice.str2et(utc)
            mjd = 51544.5 + (et - spice.deltet(et, 'ET')) / 86400
            m0 = math.floor(mjd)
            step = dut1[m0 + 1] - dut1[m0]
            if abs(step) > 0.5:
                step -= math.copysign(1.0, step)
            ut1 = dut1[m0] + step * (mjd - m0)
            leap = [s for d, s in LEAP if d <= utc[:10]][-1]
            start = [d for d, s in LEAP if d <= utc[:10]][-1]
            later = [d for d, s in LEAP if d > utc[:10]]
            xform = np.array(spice.sxform('ITRF93', 'J2000', et))
            site_j2000 = xform @ np.concatenate([site, np.zeros(3)])
            earth = np.array(spice.spkssb(399, et, 'J2000'))
            velocity = earth[3:] + site_j2000[3:]
            to_itrf = np.array(spice.pxform('J2000', 'ITRF93', et))
            la, lo = math.radians(lat), math.radians(lon)
            east = np.array([-math.sin(lo), math.cos(lo), 0])
            north = np.array([-math.sin(la) * math.cos(lo), -math.sin(la) * math.sin(lo), math.cos(la)])
            up = np.array([math.cos(la) * math.cos(lo), math.cos(la) * math.sin(lo), math.sin(la)])
            for star, ra, dec in STARS:
                u = np.array(spice.radrec(1.0, math.radians(ra), math.radians(dec)))
                apparent = np.array(spice.stelab(u, velocity))
                local = to_itrf @ apparent
                local /= np.linalg.norm(local)
                alt = math.degrees(math.asin(float(np.dot(local, up))))
                az = math.degrees(math.atan2(float(np.dot(local, east)), float(np.dot(local, north)))) % 360
                cases.append({'site': name, 'latitude': lat, 'longitude': lon, 'heightMetres': h,
                              'utc': utc + 'Z', 'star': star, 'raDegrees': ra, 'decDegrees': dec,
                              'utcTai': {'seconds': leap, 'start': start + 'T00:00:00Z',
                                         'end': (later[0] if later else '2027-01-01') + 'T00:00:00Z'},
                              'ut1MinusUtc': ut1, 'altitudeDegrees': alt, 'azimuthDegrees': az})
    result = {'sources': {k: {'sha256': PINNED[k], 'url': URLS[k]} for k in PINNED},
              'reference': {'spiceypy': spice.__version__, 'toolkit': spice.tkvrsn('TOOLKIT'),
                            'method': 'pxform/sxform ITRF93, spkssb, stelab, ellipsoid horizon',
                            'python': sys.version.split()[0], 'host': platform.platform()},
              'ellipsoid': {'equatorialRadiusKm': re, 'flattening': f},
              'tolerance': limits, 'cases': cases}
    with open(out_path, 'w') as out:
        json.dump(result, out, indent=2)
        out.write('\n')


if __name__ == '__main__':
    keys = ['kernel', 'lsk', 'pck', 'eop', 'finals']
    if len(sys.argv) != 7:
        raise SystemExit('usage: generate_star_reference.py KERNEL LSK PCK EOP FINALS OUT')
    main(dict(zip(keys, sys.argv[1:6])), sys.argv[6])
