"""Generate a DE442s position reference offline using CSPICE and IERS UT1."""

import argparse
import hashlib
import json
import math
from pathlib import Path
import platform

import spiceypy as spice


NAIF = 'https://naif.jpl.nasa.gov/pub/naif/generic_kernels/'
SOURCES = {
    'kernel': {
        'url': NAIF + 'spk/planets/de442s.bsp', 'bytes': 32701440,
        'sha256': '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c',
    },
    'lsk': {
        'url': NAIF + 'lsk/naif0012.tls', 'bytes': 5257,
        'sha256': '678e32bdb5a744117a467cd9601cd6b373f0e9bc9bbde1371d5eee39600a039b',
    },
    'pck': {
        'url': NAIF + 'pck/pck00011.tpc', 'bytes': 131226,
        'sha256': '3dff7b1dbeceaa01f25467767d3fa25816051c85d162d1edf04acb310ee28bb1',
    },
    'eop': {
        'url': NAIF + 'pck/earth_000101_270227_261201.bpc', 'bytes': 5172224,
        'sha256': '28a5b2360c908a281ede7292c5ae0679c38d65da1d250956cfea3a2ed3bff882',
        'measuredThroughUtc': '2026-12-01T00:00:00Z',
        'coverageStartTdb': '2000 JAN 01 00:01:04.183 TDB',
        'coverageEndTdb': '2027 FEB 27 00:01:09.185 TDB',
        'commentUrl': NAIF + 'pck/earth_000101_270227_261201.cmt',
    },
}
EXPECTED_TOOLKIT = ('8.2.0', 'CSPICE_N0067')
WGS84 = {'equatorialRadiusKm': 6378.137, 'flattening': 1 / 298.257223563}
LIMITS = {'measuredUt1Arcsec': 1.0, 'utcVerifiedHeightArcsec': 20.0, 'measuredDistanceKm': 0.05}


def require_pinned(key, path):
    source = SOURCES[key]
    with path.open('rb') as stream:
        digest = hashlib.file_digest(stream, 'sha256').hexdigest()
    if digest != source['sha256'] or path.stat().st_size != source['bytes']:
        raise SystemExit(f'{key} differs from the pinned source: {path}')


def position(target, utc, latitude, longitude, height):
    et = spice.str2et(utc)
    site = spice.georec(math.radians(longitude), math.radians(latitude), height / 1000,
                        WGS84['equatorialRadiusKm'], WGS84['flattening'])
    state, delay = spice.azlcpo('ELLIPSOID', str(target), et, 'CN+S', False, True,
                               site, 'EARTH', 'ITRF93')
    return {
        'target': target, 'utc': utc, 'latitude': latitude, 'longitude': longitude,
        'heightMetres': height, 'receptionTdbSeconds': et, 'emissionTdbSeconds': et - delay,
        'altitudeDegrees': math.degrees(state[2]), 'azimuthDegrees': math.degrees(state[1]),
        'distanceKm': float(state[0]), 'lightTimeSeconds': float(delay),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in SOURCES:
        parser.add_argument(key, type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    toolkit = (spice.__version__, spice.tkvrsn('TOOLKIT'))
    if toolkit != EXPECTED_TOOLKIT:
        raise SystemExit(f'unexpected reference toolkit: {toolkit}')
    for key in SOURCES:
        require_pinned(key, getattr(args, key))
    for key in SOURCES:
        spice.furnsh(str(getattr(args, key)))

    row = position(301, '2026-07-15T12:00:00Z', -16.5, 180.0, 0.0)
    result = {
        'schemaVersion': 1,
        'sources': SOURCES,
        'reference': {
            'spiceypy': toolkit[0], 'toolkit': toolkit[1], 'python': platform.python_version(),
            'method': 'CSPICE azlcpo ELLIPSOID, ITRF93, CN+S, WGS84 georec',
            'units': {'direction': 'degrees', 'distance': 'km', 'lightTime': 'seconds'},
        },
        'ellipsoid': WGS84,
        'tolerance': LIMITS,
        'cases': [row],
    }
    args.output.write_text(json.dumps(result, indent=2, allow_nan=False) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
