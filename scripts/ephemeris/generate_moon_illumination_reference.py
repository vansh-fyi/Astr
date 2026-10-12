"""Independent Moon illumination reference: CSPICE phaseq (Sun-Moon-Earth
phase angle, CN light time) and illuminated fraction (1 + cos i) / 2.
Tolerance fixed here, before the Dart comparison.
"""
import json
import math
import sys

import spiceypy as spice

from generate_topocentric_reference import PINNED, URLS, sha


def main(kernel, lsk, out_path):
    for key, path in (('kernel', kernel), ('lsk', lsk)):
        if sha(path) != PINNED[key]:
            raise SystemExit(f'{key} hash mismatch')
    spice.furnsh(kernel)
    spice.furnsh(lsk)
    cases = []
    for utc in ['2023-12-01T04:30:00', '2024-04-08T18:00:00', '2025-03-14T06:58:00',
                '2025-09-07T18:11:00', '2026-07-15T12:00:00', '2026-10-10T16:50:00']:
        et = spice.str2et(utc)
        phase = spice.phaseq(et, 'MOON', 'SUN', 'EARTH', 'CN')
        cases.append({'utc': utc + 'Z', 'phaseAngleDegrees': math.degrees(phase),
                      'illuminatedFraction': (1 + math.cos(phase)) / 2})
    result = {'sources': {k: {'sha256': PINNED[k], 'url': URLS[k]} for k in ('kernel', 'lsk')},
              'reference': {'spiceypy': spice.__version__, 'toolkit': spice.tkvrsn('TOOLKIT'),
                            'method': "phaseq(MOON, SUN, EARTH, 'CN')"},
              'tolerance': {'illuminatedFraction': 1e-6}, 'cases': cases}
    with open(out_path, 'w') as out:
        json.dump(result, out, indent=2)
        out.write('\n')


if __name__ == '__main__':
    main(*sys.argv[1:4])
