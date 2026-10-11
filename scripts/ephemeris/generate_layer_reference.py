"""Pinned CSPICE fixtures for time, ellipsoid geometry and reception light time.

No Horizons/API calls. Same-kernel model parity, not independent sky accuracy.
"""
import argparse
import hashlib
import json
from pathlib import Path

import spiceypy as spice


def generate(kernel, lsk):
    expected_kernel = '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c'
    expected_lsk = '678e32bdb5a744117a467cd9601cd6b373f0e9bc9bbde1371d5eee39600a039b'
    for path, digest in [(kernel, expected_kernel), (lsk, expected_lsk)]:
        if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise ValueError(f'Unexpected source bytes: {path}')
    if spice.__version__ != '8.2.0':
        raise ValueError('Use SpiceyPy 8.2.0')
    spice.kclear()
    spice.furnsh(str(lsk))
    spice.furnsh(str(kernel))
    # Frozen before testing the Dart layer. Model-parity limits only.
    limits = {'timeSeconds': 2e-6, 'bodyFixedKm': 1e-9,
              'receptionPositionKm': 1e-5, 'lightTimeSeconds': 1e-9,
              'stellarPositionKm': 1e-5}
    utc_cases = [('1972-01-01T00:00:00.000000Z', 10),
                 ('1972-06-30T23:59:59.500000Z', 10),
                 ('1972-07-01T00:00:00.500000Z', 11),
                 ('1999-01-01T00:00:00.000000Z', 32),
                 ('2000-01-01T12:00:00.000000Z', 32),
                 ('2015-06-30T23:59:59.500000Z', 35),
                 ('2015-07-01T00:00:00.500000Z', 36),
                 ('2016-12-31T23:59:59.500000Z', 36),
                 ('2017-01-01T00:00:00.500000Z', 37)]
    tt = [-4e9, -1e9, -1.0, 0.0, 1.0, 844128069.184, 1e9, 4e9]
    # Explicit mathematical ellipsoid inputs; not adoption of a terrestrial frame.
    ellipsoid = {'equatorialRadiusKm': 6378.137, 'flattening': 1 / 298.257223563}
    sites = [(0, 0, 0), (0, 90, 100), (90, 0, 0), (-90, -180, 0),
             (51.5, 0, 150), (-33.86, 151.21, 50), (27.99, 86.93, 8849),
             (31.5, 35.5, -430), (10, 180, 0), (10, -180, 0)]
    positions = []
    for target in [10, 301, 199, 299, 4, 5, 6, 7, 8, 9]:
        for et in [-3e9, 0, 844128069.184, 3e9]:
            state, lt = spice.spkez(target, et, 'J2000', 'CN', 399)
            apparent, _ = spice.spkez(target, et, 'J2000', 'CN+S', 399)
            observer, _ = spice.spkez(399, et, 'J2000', 'NONE', 0)
            positions.append({'target': target, 'observer': 399, 'receptionTdbSeconds': et,
                              'j2000Km': list(map(float, state[:3])),
                              'observerVelocityKmPerSecond': list(map(float, observer[3:])),
                              'stellarJ2000Km': list(map(float, apparent[:3])),
                              'lightTimeSeconds': float(lt)})
    result = {'sources': {'kernelSha256': expected_kernel, 'lskSha256': expected_lsk,
                          'lskUrl': 'https://naif.jpl.nasa.gov/pub/naif/generic_kernels/lsk/naif0012.tls'},
              'reference': {'spiceypy': spice.__version__, 'toolkit': spice.tkvrsn('TOOLKIT'),
                            'scope': 'CSPICE model parity; no apparent sky acceptance'},
              'tolerance': limits,
              'utc': [{'utc': value, 'taiMinusUtcSeconds': delta,
                       'tdbSeconds': float(spice.str2et(value))} for value, delta in utc_cases],
              'tt': [{'ttSeconds': value, 'tdbSeconds': float(spice.unitim(value, 'TT', 'TDB'))} for value in tt],
              'ellipsoid': ellipsoid,
              'sites': [{'latitudeDegrees': lat, 'longitudeDegrees': lon, 'ellipsoidHeightMetres': height,
                         'bodyFixedKm': list(map(float, spice.georec(lon * spice.rpd(), lat * spice.rpd(),
                              height / 1000, ellipsoid['equatorialRadiusKm'], ellipsoid['flattening'])))}
                        for lat, lon, height in sites],
              'receptionPositions': positions}
    spice.kclear()
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('kernel', type=Path)
    parser.add_argument('lsk', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    args.output.write_text(json.dumps(generate(args.kernel, args.lsk), indent=2) + '\n')
