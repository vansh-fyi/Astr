"""Generate a DE442s position reference offline using CSPICE and IERS UT1."""

import argparse
from datetime import date, datetime, timezone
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
FINALS = {
    'url': 'https://maia.usno.navy.mil/ser7/finals2000A.all',
    'iersUrl': 'https://datacenter.iers.org/data/9/finals2000A.all',
    'revision': '2026-11-26', 'retrievedUtc': '2026-12-02', 'bytes': 3780492,
    'sha256': '341b52348ea8ce02ca137744a7072c60504fc27d69a2a57b02d891daaa8ccfe4',
    'format': 'https://maia.usno.navy.mil/ser7/readme.finals2000A',
}
IERS_SAMPLES = {
    'path': 'test/fixtures/ephemeris/phase11_iers_ut1.json', 'bytes': 909,
    'sha256': 'fb4c0f63e10df785aad615a7ea83d93c62d5135384a21a42ce5f0b11f045b13b',
    'columns': ['MJD', 'IERS Bulletin A I/P flag', 'UT1-UTC seconds', 'formal uncertainty seconds'],
}
TARGETS = [10, 301, 199, 299, 4, 5, 6, 7, 8, 9]
EPOCHS = [
    '2000-01-01T00:01:00Z', '2005-03-20T21:00:00Z', '2012-06-30T23:00:00Z',
    '2017-08-21T18:25:00Z', '2023-12-01T04:30:00Z', '2026-07-15T12:00:00Z',
    '2026-11-22T12:00:00Z', '2027-02-26T23:59:59Z',
]
SITES = [
    ('Greenwich', 51.4779, -0.0015, 46.0), ('Mauna Kea', 19.8207, -155.4681, 4205.0),
    ('Sydney', -33.8568, 151.2153, 58.0), ('Tromsø', 69.6492, 18.9553, 100.0),
    ('Quito', -0.1807, -78.4678, 2850.0), ('Antimeridian', -16.5, 180.0, 0.0),
    ('Near-pole synthetic site', 89.8, -180.0, 0.0),
    ('Lower height bound', 31.5, 35.5, -600.0), ('Upper height bound', 28.0, 86.9, 10000.0),
]


def require_pinned(source, path):
    with path.open('rb') as stream:
        digest = hashlib.file_digest(stream, 'sha256').hexdigest()
    if digest != source['sha256'] or path.stat().st_size != source['bytes']:
        raise SystemExit(f'Input differs from its pinned source: {path}')


def finals_rows(path, mjds):
    """Extract the selected Bulletin A columns without changing their precision."""
    rows = []
    for line in path.read_text(encoding='ascii').splitlines():
        mjd = int(float(line[7:15]))
        if mjd in mjds:
            rows.append([mjd, line[57], float(line[58:68]), float(line[68:78])])
    return rows


def interpolate_dut1(utc, samples):
    instant = datetime.fromisoformat(utc)
    mjd = (instant.date() - date(1858, 11, 17)).days
    first_flag, first_dut1, first_sigma = samples[mjd]
    last_flag, last_dut1, last_sigma = samples[mjd + 1]
    seconds = (instant - datetime.combine(instant.date(), datetime.min.time(), timezone.utc)).total_seconds()
    step = last_dut1 - first_dut1
    if abs(step) > 0.5:
        # Remove the UTC offset step when interpolating within a leap-second day.
        leap = math.copysign(1, step)
        step -= leap
    else:
        leap = 0
    fraction = seconds / (86400 + leap)
    return {
        'quality': 'measured' if first_flag == last_flag == 'I' else 'predicted',
        'ut1MinusUtcSeconds': first_dut1 + step * fraction,
        'maximumEndpointFormalUncertaintySeconds': max(first_sigma, last_sigma),
    }


def position(target, utc, latitude, longitude, height):
    et = spice.str2et(utc)
    tai_minus_utc = round(spice.deltet(et, 'ET') - (et - spice.unitim(et, 'ET', 'TAI')))
    site = spice.georec(math.radians(longitude), math.radians(latitude), height / 1000,
                        WGS84['equatorialRadiusKm'], WGS84['flattening'])
    state, delay = spice.azlcpo('ELLIPSOID', str(target), et, 'CN+S', False, True,
                               site, 'EARTH', 'ITRF93')
    return {
        'target': target, 'utc': utc, 'latitude': latitude, 'longitude': longitude,
        'heightMetres': height, 'taiMinusUtcSeconds': tai_minus_utc,
        'receptionTdbSeconds': et, 'emissionTdbSeconds': et - delay,
        'altitudeDegrees': math.degrees(state[2]), 'azimuthDegrees': math.degrees(state[1]),
        'distanceKm': float(state[0]), 'lightTimeSeconds': float(delay),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in SOURCES:
        parser.add_argument(key, type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--verify-finals', type=Path, help='Audit the archived rows against the original full publication')
    args = parser.parse_args()
    toolkit = (spice.__version__, spice.tkvrsn('TOOLKIT'))
    if toolkit != EXPECTED_TOOLKIT:
        raise SystemExit(f'unexpected reference toolkit: {toolkit}')
    for key, source in SOURCES.items():
        require_pinned(source, getattr(args, key))
    repository = Path(__file__).resolve().parents[2]
    archive_path = repository / IERS_SAMPLES['path']
    require_pinned(IERS_SAMPLES, archive_path)
    archive = json.loads(archive_path.read_text(encoding='ascii'))
    samples = {mjd: (flag, dut1, sigma) for mjd, flag, dut1, sigma in archive}
    if args.verify_finals:
        require_pinned(FINALS, args.verify_finals)
        if finals_rows(args.verify_finals, samples.keys()) != archive:
            raise SystemExit('IERS archive rows differ from the full publication')
    policy = json.loads((repository / 'docs/data/astronomy-phase-11-qualification.json').read_text())
    if policy['targetNaifIds'] != TARGETS:
        raise SystemExit('Target IDs differ from the predeclared qualification matrix')
    for key in SOURCES:
        spice.furnsh(str(getattr(args, key)))

    epochs = {utc: interpolate_dut1(utc, samples) for utc in EPOCHS}
    cases = [
        {'site': name, **position(target, utc, lat, lon, height)}
        for utc in EPOCHS
        for name, lat, lon, height in SITES
        for target in TARGETS
    ]
    result = {
        'schemaVersion': 1,
        'sources': {**SOURCES, 'iersFinals': FINALS, 'iersSamples': IERS_SAMPLES},
        'reference': {
            'spiceypy': toolkit[0], 'toolkit': toolkit[1], 'python': platform.python_version(),
            'method': 'CSPICE azlcpo ELLIPSOID, ITRF93, CN+S, WGS84 georec',
            'units': {'direction': 'degrees', 'distance': 'km', 'lightTime': 'seconds'},
        },
        'ellipsoid': WGS84,
        'targetNaifIds': TARGETS,
        'tolerance': policy['operation']['limits'],
        'earthOrientation': epochs,
        'cases': cases,
    }
    args.output.write_text(json.dumps(result, indent=2, allow_nan=False) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
