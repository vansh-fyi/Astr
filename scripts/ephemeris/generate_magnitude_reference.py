"""Formula-parity reference for Astr's ranking magnitudes and Moon phase angle:
Astronomy Engine 2.1.19 (MIT), whose formulas Astr ports. Its ephemeris is
VSOP87/ELP, not DE442s, so small geometry differences remain. Tolerances are
fixed here, before the Dart comparison. Validation only.
"""
import json
import sys

import astronomy

BODIES = [(10, astronomy.Body.Sun), (301, astronomy.Body.Moon), (199, astronomy.Body.Mercury),
          (299, astronomy.Body.Venus), (4, astronomy.Body.Mars), (5, astronomy.Body.Jupiter),
          (6, astronomy.Body.Saturn), (7, astronomy.Body.Uranus), (8, astronomy.Body.Neptune),
          (9, astronomy.Body.Pluto)]


def main(out_path):
    cases = []
    for utc in ['2005-03-20T21:00:00Z', '2017-08-21T18:25:00Z', '2023-12-01T04:30:00Z',
                '2025-03-14T06:58:00Z', '2026-07-15T12:00:00Z', '2026-10-10T16:50:00Z']:
        t = astronomy.Time.Parse(utc)
        row = {'utc': utc, 'moonPhaseAngle': astronomy.MoonPhase(t), 'bodies': []}
        for naif, body in BODIES:
            info = astronomy.Illumination(body, t)
            row['bodies'].append({'target': naif, 'magnitude': info.mag, 'phaseDegrees': info.phase_angle,
                                  'ringTilt': info.ring_tilt})
        cases.append(row)
    result = {'reference': {'astronomy-engine': '2.1.19', 'licence': 'MIT'},
              'tolerance': {'magnitude': 0.05, 'moonPhaseAngleDegrees': 0.05},
              'cases': cases}
    with open(out_path, 'w') as out:
        json.dump(result, out, indent=2)
        out.write('\n')


if __name__ == '__main__':
    main(sys.argv[1])
