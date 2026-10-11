"""ERFA reference for Astr's Earth-orientation port (docs/astronomy-replacement.md).

Same-function parity (nut00b, obl06, pfw06, fw2m, era00, gmst06) and, for the
model choice, the full IAU 2006/2000A functions (gst06a, pnm06a). Tolerances are
fixed here before the Dart comparison. Validation dependency only.
"""
import json
import platform
import sys

import erfa


def main(out_path):
    limits = {'sameFunctionRadians': 1e-12, 'sameFunctionMatrix': 1e-12,
              'modelTruncationRadians': 1e-7, 'modelTruncationMatrix': 1e-7}
    # Two-part Julian dates spanning 1900-2100, including J2000 and a leap year.
    dates = [(2415020.5, 0.0), (2440587.5, 0.25), (2451545.0, 0.0), (2451545.0, -0.5),
             (2455197.5, 0.123456), (2460229.5, 0.875), (2461325.5, 0.4), (2469807.5, 0.6),
             (2488069.5, 0.0), (2488434.5, 0.999)]
    cases = []
    for d1, d2 in dates:
        dpsi, deps = erfa.nut00b(d1, d2)
        gamb, phib, psib, epsa = erfa.pfw06(d1, d2)
        # TT and UT1 are offset by about a minute here only to exercise both arguments.
        ut1 = (d1, d2 - 69.184 / 86400)
        cases.append({
            'tt': [d1, d2], 'ut1': list(ut1),
            'nutation': [float(dpsi), float(deps)],
            'meanObliquity': float(erfa.obl06(d1, d2)),
            'precessionAngles': [float(gamb), float(phib), float(psib), float(epsa)],
            'pnMatrix': erfa.fw2m(gamb, phib, psib + dpsi, epsa + deps).tolist(),
            'earthRotationAngle': float(erfa.era00(*ut1)),
            'gmst06': float(erfa.gmst06(ut1[0], ut1[1], d1, d2)),
            'gst06a': float(erfa.gst06a(ut1[0], ut1[1], d1, d2)),
            'pnm06a': erfa.pnm06a(d1, d2).tolist(),
        })
    result = {'reference': {'pyerfa': erfa.__version__, 'erfa': erfa.version.erfa_version,
                            'python': sys.version.split()[0], 'host': platform.platform()},
              'tolerance': limits, 'cases': cases}
    with open(out_path, 'w') as f:
        json.dump(result, f, indent=2)
        f.write('\n')


if __name__ == '__main__':
    main(sys.argv[1])
