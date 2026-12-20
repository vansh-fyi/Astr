#!/usr/bin/env python3
"""Independent reference for time-dependent fixed-sky records, from IAU SOFA.

Builds the pinned SOFA ANSI C release in a temporary directory and calls it for
space motion (iauPmsafe to J2000.0) and observed place (iauAtco13) with
refraction off, then finds rise and set roots by bisection. The catalogue
records are the listed stars packed in assets/sky_map/bright.bin (Hipparcos,
CDS I/239; Credit: ESA), the M31, M42 and M45 centres of OpenNGC v20260501
(CC BY-SA 4.0), read from its two files after a hash check, and clearly labelled
synthetic records.

The policies match the app so that the comparison measures the models: UT1 is
taken as UTC and polar motion is zero, so no Earth-orientation data enters the
fixture. SOFA uses its own Earth ephemeris, IAU 2006/2000A and solar light
deflection, none of which the app uses. Tolerances are fixed here, before the
Dart comparison.

  python3 -I scripts/ephemeris/generate_fixed_sky_reference.py \\
      data/reference-cache/sofa-2023-10-11/sofa_c-20231011.tar.gz \\
      assets/sky_map/bright.bin data/reference-cache/openngc-v20260501 \\
      test/fixtures/ephemeris/fixed_sky_sofa_reference.json
"""
import csv
import ctypes
import datetime as dt
import hashlib
import json
import math
import platform
import struct
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path
from zoneinfo import ZoneInfo

SOFA_SHA256 = 'd9c10833cae8b4d9361a0ffda31ec361fd1262362025bec4d4e51a880150ace2'
SOFA_URL = 'https://www.iausofa.org/s/sofa_c-20231011tar.gz'
BRIGHT_SHA256 = '563d9de3b613d574efdf0a177a53bd6917a22c471a5bd6a4cf8c3210cfcc7dc7'
OPENNGC_URL = 'https://github.com/mattiaverga/OpenNGC/tree/v20260501/database_files'
OPENNGC_SHA256 = {'NGC.csv': '840fe0c9ee1332e551b2e722a0e92726cd7b157914a3d2177602832aadd3aa9e',
                  'addendum.csv': '1d8f0914e643ada325a5a94d88d8fefad6a4937a2f77cc34f21483af22b11983'}
# The listed deep-sky objects by seed id: file and entry of the pinned release.
DEEP_SKY = [('andromeda-galaxy', 'NGC.csv', 'NGC0224'), ('orion-nebula', 'NGC.csv', 'NGC1976'),
            ('pleiades', 'addendum.csv', 'Mel022')]

TOLERANCE = {'separationArcsec': 0.1, 'eventSeconds': 1.0}
STANDARD_ALTITUDE = -34 / 60

LISTED = [('sirius', 32349), ('canopus', 30438), ('arcturus', 69673), ('vega', 91262),
          ('capella', 24608), ('rigel', 24436), ('procyon', 37279), ('betelgeuse', 27989),
          ('altair', 97649), ('aldebaran', 21421)]


def synthetic(name, ra, dec, pm_ra=None, pm_dec=None, parallax=None, rv=None):
    return {'id': name, 'kind': 'synthetic', 'raDegrees': ra, 'decDegrees': dec, 'epochJulianYear': 1991.25,
            'pmRaCosDecMasPerYear': pm_ra, 'pmDecMasPerYear': pm_dec, 'parallaxMas': parallax,
            'radialVelocityKmPerSecond': rv}


# Invented values that exercise the model. None of them is a measurement.
SYNTHETIC = [
    synthetic('synthetic-high-motion', 269.45, 4.7, -800.0, 10300.0, 545.0, -110.0),
    synthetic('synthetic-near-pole', 37.95, 89.99, 500.0, -500.0),
    synthetic('synthetic-ra-wrap', 359.9999, -30.0, 2000.0, 0.0, 100.0, 20.0),
    synthetic('synthetic-near-parallax', 120.0, 10.0, parallax=750.0),
    synthetic('synthetic-motion-only', 200.0, -55.0, -3000.0, 800.0),
    synthetic('synthetic-non-positive-parallax', 200.0, -55.0, -3000.0, 800.0, -2.0, 50.0),
]

SITES = [('greenwich', 51.4779, -0.0015, 46.0, 'Europe/London'),
         ('quito', -0.1807, -78.4678, 2850.0, 'America/Guayaquil'),
         ('sydney', -33.8568, 151.2153, 58.0, 'Australia/Sydney'),
         ('tromso', 69.6492, 18.9553, 100.0, 'Europe/Oslo')]
INSTANTS = ['2000-01-02T00:00:00Z', '2010-06-21T03:00:00Z', '2026-12-19T22:00:00Z', '2027-02-20T05:00:00Z']
EVENT_DAYS = [(star, site, day) for star in ('arcturus', 'sirius', 'synthetic-high-motion', 'andromeda-galaxy')
              for site in ('greenwich', 'quito', 'sydney') for day in ('2010-06-21', '2027-01-15')]
TRAJECTORY = ('arcturus', 'greenwich', '2027-01-15T18:00:00Z', '2027-01-16T06:00:00Z')


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def sexagesimal(text):
    """'-05:23:22.8' as a signed number in the unit of its first field."""
    whole, minutes, seconds = (float(part) for part in text.lstrip('+-').split(':'))
    return (-1 if text.startswith('-') else 1) * (whole + minutes / 60 + seconds / 3600)


def openngc_centres(directory):
    """The J2000 centres of the listed deep-sky objects, with no motion."""
    centres = []
    for name, file, entry in DEEP_SKY:
        path = Path(directory) / file
        if sha(path) != OPENNGC_SHA256[file]:
            raise SystemExit(f'hash mismatch: {path}')
        with open(path, newline='', encoding='utf-8') as text:
            [row] = [r for r in csv.DictReader(text, delimiter=';') if r['Name'] == entry]
        centres.append({'id': name, 'kind': 'centre', 'entry': entry, 'raDegrees': sexagesimal(row['RA']) * 15,
                        'decDegrees': sexagesimal(row['Dec']), 'epochJulianYear': 2000.0,
                        'pmRaCosDecMasPerYear': None, 'pmDecMasPerYear': None, 'parallaxMas': None,
                        'radialVelocityKmPerSecond': None})
    return centres


def build_sofa(archive, directory):
    with tarfile.open(archive) as tar:
        tar.extractall(directory, filter='data')
    sources = [str(p) for p in sorted(Path(directory).glob('sofa/*/c/src/*.c')) if not p.name.startswith('t_')]
    if not sources:
        raise SystemExit('no SOFA sources in the archive')
    library = str(Path(directory) / 'libsofa.so')
    subprocess.run(['cc', '-shared', '-fPIC', '-O2', '-o', library, *sources, '-lm'], check=True)
    return ctypes.CDLL(library)


class Sofa:
    def __init__(self, library):
        d, p = ctypes.c_double, ctypes.POINTER(ctypes.c_double)
        self.dtf2d = library.iauDtf2d
        self.dtf2d.argtypes = [ctypes.c_char_p] + [ctypes.c_int] * 5 + [d, p, p]
        self.pmsafe = library.iauPmsafe
        self.pmsafe.argtypes = [d] * 10 + [p] * 6
        self.atco13 = library.iauAtco13
        self.atco13.argtypes = [d] * 18 + [p] * 6

    def catalogue_at_j2000(self, star):
        """ICRS arguments for iauAtco13, which expects epoch J2000.0."""
        ra, dec = math.radians(star['raDegrees']), math.radians(star['decDegrees'])
        parallax = star['parallaxMas']
        known = parallax is not None and parallax > 0
        moving = star['pmRaCosDecMasPerYear'] is not None
        if not moving and not known:
            return ra, dec, 0.0, 0.0, 0.0, 0.0
        mas = math.radians(1 / 3600000)
        # SOFA takes dRA/dt, so divide the published mu alpha star by cos(dec) once.
        pr = (star['pmRaCosDecMasPerYear'] or 0) * mas / math.cos(dec)
        pd = (star['pmDecMasPerYear'] or 0) * mas
        px = parallax / 1000 if known else 0.0
        rv = (star['radialVelocityKmPerSecond'] or 0.0) if known else 0.0
        out = [ctypes.c_double() for _ in range(6)]
        epoch = 2451545.0 + (star['epochJulianYear'] - 2000) * 365.25
        status = self.pmsafe(ra, dec, pr, pd, px, rv, 2400000.5, epoch - 2400000.5, 2451545.0, 0.0,
                             *map(ctypes.byref, out))
        if status < 0:
            raise SystemExit(f"iauPmsafe failed for {star['id']}: {status}")
        ra2, dec2, pr2, pd2, px2, rv2 = (v.value for v in out)
        # iauPmsafe substitutes a small parallax when none is given. Drop it again.
        return ra2, dec2, pr2, pd2, px2 if known else 0.0, rv2 if known else 0.0

    def observed(self, catalogue, site, instant):
        u1, u2 = ctypes.c_double(), ctypes.c_double()
        seconds = instant.second + instant.microsecond / 1e6
        if self.dtf2d(b'UTC', instant.year, instant.month, instant.day, instant.hour, instant.minute,
                      seconds, ctypes.byref(u1), ctypes.byref(u2)) < 0:
            raise SystemExit(f'iauDtf2d failed for {instant}')
        out = [ctypes.c_double() for _ in range(6)]
        _, latitude, longitude, height, _zone = site
        status = self.atco13(*catalogue, u1.value, u2.value, 0.0, math.radians(longitude), math.radians(latitude),
                             height, 0.0, 0.0, 0.0, 0.0, 0.0, 0.55, *map(ctypes.byref, out))
        if status < 0:
            raise SystemExit(f'iauAtco13 failed at {instant}: {status}')
        azimuth, zenith = out[0].value, out[1].value
        return 90 - math.degrees(zenith), math.degrees(azimuth)


def parse(text):
    return dt.datetime.fromisoformat(text.replace('Z', '+00:00'))


def stamp(instant):
    return instant.astimezone(dt.timezone.utc).strftime('%Y-%m-%dT%H:%M:%S.%f')[:-3] + 'Z'


def crossings(sofa, catalogue, site, start, end):
    def residual(at):
        return sofa.observed(catalogue, site, at)[0] - STANDARD_ALTITUDE

    found, step = [], dt.timedelta(minutes=10)
    a, fa = start, residual(start)
    while a < end:
        b = min(a + step, end)
        fb = residual(b)
        if (fa < 0) != (fb < 0):
            lo, hi = a, b
            while (hi - lo).total_seconds() > 0.01:
                mid = lo + (hi - lo) / 2
                if (residual(mid) < 0) == (fa < 0):
                    lo = mid
                else:
                    hi = mid
            found.append({'kind': 'rise' if fa < 0 else 'set', 'utc': stamp(lo + (hi - lo) / 2)})
        a, fa = b, fb
    return found


def main(archive, bright, openngc, out_path):
    for path, expected in ((archive, SOFA_SHA256), (bright, BRIGHT_SHA256)):
        if sha(path) != expected:
            raise SystemExit(f'hash mismatch: {path}')
    rows = {r[0]: r for r in struct.iter_unpack('<I6f', Path(bright).read_bytes())}
    stars = []
    for name, hip in LISTED:
        _, _, ra, dec, pm_ra, pm_dec, _ = rows[hip]
        stars.append({'id': name, 'kind': 'catalogue', 'hip': hip, 'raDegrees': math.degrees(ra),
                      'decDegrees': math.degrees(dec), 'epochJulianYear': 1991.25,
                      'pmRaCosDecMasPerYear': pm_ra, 'pmDecMasPerYear': pm_dec, 'parallaxMas': None,
                      'radialVelocityKmPerSecond': None})
    stars += openngc_centres(openngc) + SYNTHETIC
    by_id = {s['id']: s for s in stars}
    sites = {s[0]: s for s in SITES}

    with tempfile.TemporaryDirectory() as directory:
        sofa = Sofa(build_sofa(archive, directory))
        catalogue = {name: sofa.catalogue_at_j2000(star) for name, star in by_id.items()}
        positions = []
        for name in by_id:
            for site in SITES:
                for instant in INSTANTS:
                    altitude, azimuth = sofa.observed(catalogue[name], site, parse(instant))
                    positions.append({'star': name, 'site': site[0], 'utc': instant,
                                      'altitudeDegrees': altitude, 'azimuthDegrees': azimuth})
        events = []
        for name, site_name, day in EVENT_DAYS:
            zone = ZoneInfo(sites[site_name][4])
            date = dt.date.fromisoformat(day)
            start = dt.datetime.combine(date, dt.time(), zone).astimezone(dt.timezone.utc)
            end = dt.datetime.combine(date + dt.timedelta(days=1), dt.time(), zone).astimezone(dt.timezone.utc)
            events.append({'star': name, 'site': site_name, 'startUtc': stamp(start), 'endUtc': stamp(end),
                           'crossings': crossings(sofa, catalogue[name], sites[site_name], start, end)})
        name, site_name, first, last = TRAJECTORY
        at, samples = parse(first), []
        while at <= parse(last):
            samples.append({'utc': stamp(at), 'altitudeDegrees': sofa.observed(catalogue[name], sites[site_name], at)[0]})
            at += dt.timedelta(minutes=15)
        trajectory = {'star': name, 'site': site_name, 'startUtc': first, 'endUtc': last, 'samples': samples}

    compiler = subprocess.run(['cc', '--version'], check=True, capture_output=True, text=True).stdout.splitlines()[0]
    result = {
        'sources': {'sofa_c-20231011.tar.gz': {'sha256': SOFA_SHA256, 'url': SOFA_URL},
                    'assets/sky_map/bright.bin': {'sha256': BRIGHT_SHA256,
                                                  'credit': 'Hipparcos (CDS I/239); Credit: ESA; CC BY-NC 3.0 IGO'},
                    'OpenNGC v20260501': {'sha256': OPENNGC_SHA256, 'url': OPENNGC_URL,
                                          'credit': 'OpenNGC by Mattia Verga; CC BY-SA 4.0'}},
        'reference': {'method': 'iauPmsafe to J2000.0, iauAtco13 without refraction, bisected roots',
                      'compiler': compiler, 'python': sys.version.split()[0], 'host': platform.platform()},
        'policy': {'ut1MinusUtcSeconds': 0, 'polarMotion': 0, 'refraction': 'none',
                   'eventAltitudeDegrees': STANDARD_ALTITUDE},
        'tolerance': TOLERANCE,
        'stars': stars,
        'sites': [{'id': s[0], 'latitude': s[1], 'longitude': s[2], 'heightMetres': s[3], 'timeZone': s[4]}
                  for s in SITES],
        'positions': positions,
        'events': events,
        'trajectory': trajectory,
    }
    with open(out_path, 'w') as out:
        json.dump(result, out, indent=1)
        out.write('\n')
    print(f'{len(stars)} records, {len(positions)} positions, {len(events)} event days, '
          f'{len(samples)} curve samples')


if __name__ == '__main__':
    if len(sys.argv) != 5:
        raise SystemExit('usage: generate_fixed_sky_reference.py SOFA_TARBALL BRIGHT_BIN OPENNGC_DIR OUT')
    main(*sys.argv[1:5])
