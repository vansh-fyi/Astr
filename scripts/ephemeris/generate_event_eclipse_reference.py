"""Generate an independent reference for lunar eclipses and their contacts.

The reference is CSPICE (spiceypy and numpy), on the same unmodified DE442s the app reads, and it
follows the owner's convention OQ-6 (docs/celestial-events.md): the NASA GSFC Five Millennium Catalog
of Lunar Eclipses (Espenak and Meeus), which enlarges Earth's shadows by Danjon's method:

    penumbral radius  Rp = 1.01 * Pm + Ss + Ps
    umbral radius     Ru = 1.01 * Pm - Ss + Ps

where Pm is the Moon's equatorial horizontal parallax, Ss the Sun's geocentric semi-diameter and Ps
the Sun's equatorial horizontal parallax, with the Moon's radius k = 0.2724880 Earth equatorial radii.
Contacts are the tangencies of the Moon's limb with the penumbra (P1, P4) and the umbra (U1, U4
external, U2, U3 internal); greatest eclipse is the instant the Moon's centre is closest to the shadow
axis.

Geometry, all geocentric and in J2000 (the angles do not depend on the frame):
the shadow axis points away from the Sun's apparent direction, light time and annual aberration
(spkezr 'LT+S'); the Moon is where it is at the instant (spkezr 'NONE'). The aberration term is the
20.5 arcsec displacement of the shadow caused by Earth's motion during the light's travel to the Moon
(about 38 km, 1.3 s at 30 km/s), which is what the catalogue's apparent Sun carries; leaving it out
shifts every contact by about 38 s. No site. The angular distance of the Moon's centre from the axis
is the CSPICE vsep of the Moon and the anti-solar direction.

The app finds the same instants with its own scan, golden-section search and bisection on its own
SPK reader. This script uses a different code path (CSPICE reader, a derivative-sign search for
greatest eclipse, an outward walk then bisection for contacts), so agreement is two implementations
of one convention on one kernel, not an observation of the sky.

The catalogue is then read from the NASA pages: published greatest-eclipse time (Terrestrial
Dynamical Time), magnitudes and the durations of the penumbral, partial and total phases. The
catalogue lists no contact clock times; contacts are derived as the greatest eclipse minus and plus
half the published duration, and the reference's own asymmetry about greatest eclipse is recorded.
When a page cannot be read or no longer matches its pinned digest the published section is recorded
as not run and the generator still succeeds.

No user or device coordinate exists here: every CSPICE call is geocentric.

Solar eclipses (plan 19-21, global events only) are added under the key `solarEclipses`. The shadow
axis is the line through the Moon's centre and the Sun's apparent centre (the same two places as above,
the same owner constants of decision OQ-6). Gamma is the perpendicular distance of Earth's centre from
that axis in Earth equatorial radii, signed positive when the axis crosses the fundamental plane north of
Earth's centre; the penumbral and umbral radii at the fundamental plane (the plane through Earth's centre
perpendicular to the axis) follow from the Sun's and Moon's radii and their distance; greatest eclipse is
the minimum of gamma, the catalogue's definition. `--solar-only` rewrites only that section (and the
limits block) of an existing fixture, so the lunar section and its pinned PDF check stay as they were.
"""

import argparse
from datetime import datetime, timezone
import hashlib
import html
import json
import math
from pathlib import Path
import platform
import re
import shutil
import subprocess
import urllib.error
import urllib.request

import erfa
import numpy as np
import spiceypy as spice

from generate_phase11_topocentric_reference import (
    EXPECTED_TOOLKIT, SOURCES, require_pinned,
)


# Declared before any comparison is made, and written into the output first.
LIMITS = {
    'lunarLikeForLikeSeconds': 10.0,
    'publishedContactSeconds': 180.0,
    'publishedGreatestSeconds': 120.0,
    'publishedMagnitude': 0.01,
    # Solar eclipses (plan 19-21), declared before any solar comparison. The first and third are the
    # plan's own; the contact and gamma limits are added here for the global penumbral contacts and
    # gamma, which the plan names but gives no number for.
    'solarGlobalGreatestSeconds': 30.0,
    'solarGlobalContactSeconds': 30.0,
    'solarGlobalGamma': 0.001,
    'publishedGamma': 0.01,
    # Local circumstances at a site (plan 19-34), declared before any local comparison. The contact limit
    # is the plan's own; the maximum, magnitude and obscuration limits are added here for the quantities
    # the plan names but gives no number for.
    'localContactSeconds': 10.0,
    'localMaximumSeconds': 10.0,
    'localMagnitude': 0.001,
    'localObscuration': 0.001,
    'referenceRefinementSeconds': 0.1,
    'declaredBeforeComparison': True,
}
SPAN = ('2026-01-01T00:00:00', '2028-12-31T23:59:59')
MOON, SUN, EARTH = 301, 10, 399

# The convention (owner decision OQ-6). Earth's equatorial radius and the Sun's radius are not
# published by the catalogue; they are the pinned NAIF pck00011.tpc values, read back from the
# furnished kernel and required to equal these.
NASA = 'https://eclipse.gsfc.nasa.gov/'
CONVENTION = {
    'decision': 'OQ-6 in 19-OWNER-DECISIONS.md',
    'name': "NASA GSFC Five Millennium Catalog of Lunar Eclipses (Danjon's shadow enlargement)",
    'umbralRadius': 'Ru = 1.01 * Pm - Ss + Ps',
    'penumbralRadius': 'Rp = 1.01 * Pm + Ss + Ps',
    'enlargement': 1.01,
    'moonRadiusEarthRadii': 0.2724880,
    'moonRadiusSource': 'NASA/TP-2009-214173 section 1.3, k = 0.2724880 (mean over the lunar topography)',
    'earthEquatorialRadiusKm': 6378.1366,
    'sunRadiusKm': 695700.0,
    'radiiSource': 'pinned NAIF pck00011.tpc BODY399_RADII and BODY10_RADII; the catalogue publishes neither',
    'contacts': 'P1 and P4: Moon limb externally tangent to the penumbra; U1 and U4: externally tangent '
                'to the umbra; U2 and U3: internally tangent to the umbra',
    'greatestEclipse': "the instant the Moon's centre is closest to the axis of Earth's shadow",
    'shadowAxis': "away from the Sun's apparent geocentric direction, light time and annual aberration "
                  "(CSPICE LT+S): Earth's motion during the light's travel to the Moon moves the shadow",
    'moonPlace': 'geometric at the instant (CSPICE NONE)',
    'limitsAreProposals': False,
}
# Pins of the catalogue documents the convention and the published rows were read from.
PINNED_PAGES = {
    'shadow': {
        'url': NASA + 'LEcat5/shadow.html', 'bytes': 18980,
        'sha256': '95b466d625a292a16f3d6f1a3aa9e7e4fb5224a2e13b4fd9a5252ff5de20841f',
        'needs': ['Rp = 1.01 * Pm + Ss + Ps', 'Ru = 1.01 * Pm - Ss + Ps', "Danjon's enlargement method"],
    },
    'figure': {
        'url': NASA + 'LEcat5/figure.html', 'bytes': 23211,
        'sha256': '550e5238ff6e7a4ac0704eb4722eb6aa7e992b985ae5a4f2a51c9ea93de65430',
        'needs': ['Instant of first exterior tangency of the Moon with the Penumbra',
                  'Instant of first interior tangency of the Moon with the Umbra'],
    },
    'key': {
        'url': NASA + 'LEcat5/LEcatkey.html', 'bytes': 12756,
        'sha256': '84013fdc74d8a8b114fdcd9dbc1b493493d7f07b3e2ad8bc45276dc2169308b4',
        'needs': ["closest to the axis of Earth's umbral shadow"],
    },
    'catalogue': {
        'url': NASA + 'LEcat5/LE2001-2100.html', 'bytes': 78017,
        'sha256': '0f640913669a640418f05c173cea0bdeca194fcac6b5b196b6b9ab1b08122792',
        'needs': ['Catalog of Lunar Eclipses'],
    },
}
COPYRIGHT_URL = NASA + 'SEpubs/copyright.html'
CATALOGUE_PDF = {
    'url': NASA + '5MCLE/5MKLE-214173.pdf', 'bytes': 14477450,
    'sha256': 'c21e3d13662669ef7609a9624061fcbd9e16d666c97733b5013762019d1fee60',
    'k': 'k=0.2724880',
}
MONTHS = {name: i + 1 for i, name in enumerate(
    ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'))}


def wrap180(degrees):
    wrapped = degrees % 360.0
    return wrapped - 360.0 if wrapped > 180.0 else wrapped


def utc(et):
    return spice.et2utc(et, 'ISOC', 3) + 'Z'


def longitude(target, et):
    state, _ = spice.spkezr(str(target), et, 'ECLIPJ2000', 'LT', 'EARTH')
    return math.degrees(math.atan2(state[1], state[0]))


class Shadow:
    """The shadow geometry of one convention at one instant."""

    def __init__(self, rsun_km, earth_km, k, bracket_scale, parallax_scale):
        self.rsun, self.re, self.k = rsun_km, earth_km, k
        self.bracket_scale, self.parallax_scale = bracket_scale, parallax_scale

    def at(self, et):
        moon, _ = spice.spkezr(str(MOON), et, 'J2000', 'NONE', 'EARTH')
        sun, _ = spice.spkezr(str(SUN), et, 'J2000', 'LT+S', 'EARTH')
        moon_km = float(np.linalg.norm(moon[:3]))
        sun_km = float(np.linalg.norm(sun[:3]))
        # Angular distance of the Moon's centre from the shadow axis (the anti-solar direction).
        axis = spice.vsep(moon[:3], -sun[:3])
        pm = math.asin(self.re / moon_km)
        ss = math.asin(self.rsun / sun_km)
        ps = math.asin(self.re / sun_km)
        sm = math.asin(self.k * self.re / moon_km)
        # Danjon (the catalogue's): Rp = 1.01 * Pm + Ss + Ps, so bracket_scale 1 and parallax_scale 1.01.
        # Chauvenet (sensitivity only): Rp = 1.02 * (0.998340 * Pm + Ss + Ps).
        penumbra = self.bracket_scale * (self.parallax_scale * pm + ss + ps)
        umbra = self.bracket_scale * (self.parallax_scale * pm - ss + ps)
        return {'axis': axis, 'penumbra': penumbra, 'umbra': umbra, 'moonRadius': sm,
                'moonKm': moon_km}

    def margins(self, et):
        """Distance minus the sum or difference of radii for P (penumbra), U (umbra) and T (total)."""
        g = self.at(et)
        return (g['axis'] - (g['penumbra'] + g['moonRadius']),
                g['axis'] - (g['umbra'] + g['moonRadius']),
                g['axis'] - (g['umbra'] - g['moonRadius']))


DANJON = dict(bracket_scale=1.0, parallax_scale=CONVENTION['enlargement'])
CHAUVENET = dict(bracket_scale=1.02, parallax_scale=0.998340)


def bisect(func, left, right):
    """Root of a function that changes sign in [left, right], to the declared refinement."""
    f_left = func(left)
    while right - left > LIMITS['referenceRefinementSeconds']:
        middle = (left + right) / 2
        f_middle = func(middle)
        if (f_middle < 0) == (f_left < 0):
            left, f_left = middle, f_middle
        else:
            right = middle
    return (left + right) / 2


def full_moons(start, end):
    """Every instant the Moon minus Sun ecliptic longitude is 180 degrees (6 hour samples)."""
    def residual(et):
        return wrap180(longitude(MOON, et) - longitude(SUN, et) - 180.0)

    found = []
    step = 6 * 3600.0
    previous_et, previous = start, residual(start)
    for i in range(1, math.ceil((end - start) / step) + 1):
        et = min(start + i * step, end)
        value = residual(et)
        if (previous < 0) != (value < 0) and abs(previous) < 90 and abs(value) < 90:
            found.append(bisect(residual, previous_et, et))
        previous_et, previous = et, value
    return found


def greatest_eclipse(shadow, centre):
    """The instant of the minimum axis distance: the sign change of the central difference."""
    half = 30.0

    def slope(et):
        return shadow.at(et + half)['axis'] - shadow.at(et - half)['axis']

    left, right = centre - 4 * 3600.0, centre + 4 * 3600.0
    if not (slope(left) < 0 < slope(right)):
        raise SystemExit(f'no single minimum of the axis distance near {utc(centre)}')
    return bisect(slope, left, right)


def walk_to_contact(shadow, index, greatest, direction):
    """Walk outward from greatest eclipse in 5 minute steps to where the margin turns positive, then bisect."""
    def margin(et):
        return shadow.margins(et)[index]

    step = 300.0
    inner = greatest
    for _ in range(int(8 * 3600 / step)):
        outer = inner + direction * step
        if margin(outer) > 0:
            lo, hi = (outer, inner) if direction < 0 else (inner, outer)
            return bisect(margin, lo, hi)
        inner = outer
    raise SystemExit(f'no contact within 8 hours of {utc(greatest)}')


def eclipse_at(shadow, centre):
    """One full moon's eclipse, or None when the Moon misses the penumbra."""
    greatest = greatest_eclipse(shadow, centre)
    pen, umb, tot = shadow.margins(greatest)
    if pen >= 0:
        return None
    g = shadow.at(greatest)
    sm = g['moonRadius']
    contacts = {'P1': walk_to_contact(shadow, 0, greatest, -1), 'P4': walk_to_contact(shadow, 0, greatest, +1)}
    kind = 'penumbral'
    if umb < 0:
        kind = 'partial'
        contacts['U1'] = walk_to_contact(shadow, 1, greatest, -1)
        contacts['U4'] = walk_to_contact(shadow, 1, greatest, +1)
        if tot < 0:
            kind = 'total'
            contacts['U2'] = walk_to_contact(shadow, 2, greatest, -1)
            contacts['U3'] = walk_to_contact(shadow, 2, greatest, +1)
    ordered = ('P1', 'U1', 'U2', 'U3', 'U4', 'P4')
    return {
        'type': kind, 'greatest': greatest,
        'contacts': {name: contacts[name] for name in ordered if name in contacts},
        'penumbralMagnitude': (g['penumbra'] + sm - g['axis']) / (2 * sm),
        'umbralMagnitude': (g['umbra'] + sm - g['axis']) / (2 * sm),
        'gammaEarthRadii': g['moonKm'] * math.sin(g['axis']) / shadow.re,
    }


def eclipses(shadow, start, end):
    """Every lunar eclipse in the span, in time order."""
    found = []
    for centre in full_moons(start - 3600.0, end + 3600.0):
        eclipse = eclipse_at(shadow, centre)
        if eclipse is not None and start <= eclipse['greatest'] < end:
            found.append(eclipse)
    return found


def serialise(eclipse):
    return {
        'type': eclipse['type'],
        'greatestUtc': utc(eclipse['greatest']),
        'contacts': {name: utc(et) for name, et in eclipse['contacts'].items()},
        'penumbralMagnitude': round(eclipse['penumbralMagnitude'], 5),
        'umbralMagnitude': round(eclipse['umbralMagnitude'], 5),
        'gammaEarthRadii': round(eclipse['gammaEarthRadii'], 5),
        'asymmetrySeconds': {
            side: round(
                (eclipse['greatest'] - eclipse['contacts'][first]) - (eclipse['contacts'][last] - eclipse['greatest']), 1)
            for side, (first, last) in (('penumbral', ('P1', 'P4')), ('umbral', ('U1', 'U4')),
                                        ('total', ('U2', 'U3')))
            if first in eclipse['contacts']
        },
    }


def sensitivity(base, start, end, earth_km, k):
    """How far the contacts move when the convention or the Sun's radius changes.

    The Sun radius alternative is the IAU 1976 value (696000 km). The enlargement alternative is
    Chauvenet's 1/50 (Rp = 1.02 * (0.998340 * Pm + Ss + Ps)), the convention of the Astronomical
    Almanac. The same full moons and contacts are recomputed, nothing else changes.
    """
    out = {}
    for label, shadow in (
        ('sunRadius696000', Shadow(696000.0, earth_km, k, **DANJON)),
        ('chauvenet', Shadow(CONVENTION['sunRadiusKm'], earth_km, k, **CHAUVENET)),
    ):
        other = eclipses(shadow, start, end)
        worst = {}
        per_eclipse = {}
        changed = []
        by_greatest = {round(e['greatest'] / 86400.0): e for e in other}
        for eclipse in base:
            twin = by_greatest.get(round(eclipse['greatest'] / 86400.0))
            if twin is None:
                changed.append({'greatestUtc': utc(eclipse['greatest']), 'change': 'no eclipse'})
                continue
            if twin['type'] != eclipse['type']:
                changed.append({'greatestUtc': utc(eclipse['greatest']),
                                'change': f"{eclipse['type']} becomes {twin['type']}"})
            for name, et in eclipse['contacts'].items():
                if name in twin['contacts']:
                    shift = abs(twin['contacts'][name] - et)
                    worst[name] = max(worst.get(name, 0.0), shift)
                    key = utc(eclipse['greatest'])
                    per_eclipse[key] = max(per_eclipse.get(key, 0.0), shift)
        out[label] = {
            'largestContactShiftSecondsByContact': {name: round(value, 1) for name, value in sorted(worst.items())},
            'largestContactShiftSeconds': round(max(worst.values()), 1),
            'largestContactShiftSecondsByEclipse': {key: round(value, 1) for key, value in per_eclipse.items()},
            'classificationChanges': changed,
            'eclipsesFound': len(other),
        }
    return out


def fetch(url):
    request = urllib.request.Request(url, headers={'User-Agent': 'reference-generator'})
    with urllib.request.urlopen(request, timeout=90) as response:
        body = response.read()
    return body, {
        'url': url, 'retrievedUtc': datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
        'bytes': len(body), 'sha256': hashlib.sha256(body).hexdigest(),
    }


def page_text(body):
    text = re.sub(r'<script.*?</script>', ' ', body.decode('latin-1'), flags=re.S)
    return html.unescape(re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', ' ', text)))


ROW = re.compile(
    r'^\s*(\d{5})\s+(-?\d{4})\s+([A-Z][a-z]{2})\s+(\d{2})\s+(\d{2}):(\d{2}):(\d{2})\s+(-?\d+)\s+(-?\d+)\s+(\d+)\s+'
    r'(\S+)\s+(\S+)\s+(-?[\d.]+)\s+(-?[\d.]+)\s+(-?[\d.]+)\s+([\d.]+)\s+(-|[\d.]+)\s+(-|[\d.]+)\s+(\d+[NS])\s+(\d+[EW])\s*$')


def parse_catalogue(body, first_year, last_year):
    """Catalogue rows of the years, from the page's preformatted block, tags stripped."""
    rows = []
    for line in html.unescape(re.sub(r'<[^>]+>', '', body.decode('latin-1'))).splitlines():
        match = ROW.match(line)
        if not match:
            continue
        (number, year, month, day, hh, mm, ss, delta_t, luna, saros, kind, qse, gamma, pen, umb, pen_d, par_d,
         tot_d, lat, lng) = match.groups()
        if not first_year <= int(year) <= last_year:
            continue
        rows.append({
            'catalogueNumber': number, 'date': f'{year} {month} {day}', 'greatestTd': f'{hh}:{mm}:{ss}',
            'deltaTSeconds': int(delta_t), 'type': kind[0], 'gamma': float(gamma),
            'penumbralMagnitude': float(pen), 'umbralMagnitude': float(umb),
            'penumbralMinutes': float(pen_d), 'partialMinutes': None if par_d == '-' else float(par_d),
            'totalMinutes': None if tot_d == '-' else float(tot_d),
        })
    return rows


def published_section(references, enabled, pdf_path):
    """The catalogue's rows for the span, compared with the reference; never fails the generator."""
    limits = {key: LIMITS[key] for key in ('publishedContactSeconds', 'publishedGreatestSeconds',
                                           'publishedMagnitude')}
    if not enabled:
        return {'status': 'not run', 'reason': 'disabled with --no-published', 'limits': limits}
    try:
        documents = {}
        bodies = {}
        for key, pin in PINNED_PAGES.items():
            body, record = fetch(pin['url'])
            text = page_text(body)
            record['pinnedSha256'] = pin['sha256']
            record['pinMatches'] = record['sha256'] == pin['sha256'] and record['bytes'] == pin['bytes']
            record['phrasesFound'] = all(phrase in text for phrase in pin['needs'])
            documents[key] = record
            bodies[key] = body
            if not record['pinMatches'] or not record['phrasesFound']:
                raise ValueError(f"{pin['url']} no longer matches its pin or its stated convention")
        copyright_body, copyright_record = fetch(COPYRIGHT_URL)
        credit = re.search(r'Please credit with "([^"]+)"', page_text(copyright_body))
        if credit is None:
            raise ValueError('the copyright page states no credit line')
        copyright_record['creditLine'] = credit.group(1)
        pdf = {'url': CATALOGUE_PDF['url'], 'bytes': CATALOGUE_PDF['bytes'], 'sha256': CATALOGUE_PDF['sha256'],
               'kStatement': CATALOGUE_PDF['k'], 'verifiedThisRun': False}
        if pdf_path is not None:
            with pdf_path.open('rb') as stream:
                digest = hashlib.file_digest(stream, 'sha256').hexdigest()
            if digest != CATALOGUE_PDF['sha256'] or pdf_path.stat().st_size != CATALOGUE_PDF['bytes']:
                raise ValueError('the supplied catalogue PDF differs from its pin')
            tool = shutil.which('pdftotext')
            if tool is None:
                raise ValueError('pdftotext is needed to read k from the supplied PDF')
            text = subprocess.run([tool, '-layout', str(pdf_path), '-'], check=True, capture_output=True).stdout
            if CATALOGUE_PDF['k'] not in text.decode('utf-8', 'replace'):
                raise ValueError('the catalogue PDF does not state ' + CATALOGUE_PDF['k'])
            pdf['verifiedThisRun'] = True
        rows = parse_catalogue(bodies['catalogue'], 2026, 2028)
    except (urllib.error.URLError, OSError, ValueError, subprocess.CalledProcessError) as error:
        return {'status': 'not run', 'reason': f'{type(error).__name__}: {error}', 'limits': limits}

    entries, unmatched = [], []
    used = set()
    for row in rows:
        year, month, day = row['date'].split()
        # TDT is CSPICE's name for Terrestrial Time; the catalogue's TD is the same uniform scale.
        et = spice.str2et(f"{year} {month.upper()} {day} {row['greatestTd']} TDT")
        match = min(range(len(references)), key=lambda i: abs(references[i]['greatest'] - et))
        if abs(references[match]['greatest'] - et) > 86400.0:
            unmatched.append({'row': row['catalogueNumber'], 'reason': 'no reference eclipse within a day'})
            continue
        used.add(match)
        reference = references[match]
        entry = {
            **row,
            'greatestUtcAtAppOffset': utc(et),
            'matchedReferenceGreatestUtc': utc(reference['greatest']),
            'contacts': {},
        }
        # Contacts the catalogue implies: greatest eclipse minus and plus half the phase duration.
        for names, minutes in ((('P1', 'P4'), row['penumbralMinutes']), (('U1', 'U4'), row['partialMinutes']),
                               (('U2', 'U3'), row['totalMinutes'])):
            if minutes is not None:
                entry['contacts'][names[0]] = utc(et - minutes * 30.0)
                entry['contacts'][names[1]] = utc(et + minutes * 30.0)
        entry['referenceMinusPublished'] = {
            'greatestSeconds': round(reference['greatest'] - et, 1),
            'contactsSeconds': {name: round(reference['contacts'][name] - spice.str2et(value[:-1]), 1)
                                for name, value in entry['contacts'].items() if name in reference['contacts']},
            'penumbralMagnitude': round(reference['penumbralMagnitude'] - row['penumbralMagnitude'], 4),
            'umbralMagnitude': round(reference['umbralMagnitude'] - row['umbralMagnitude'], 4),
            'typeAgrees': {'N': 'penumbral', 'P': 'partial', 'T': 'total'}[row['type']] == reference['type'],
        }
        entries.append(entry)
    extra = [utc(references[i]['greatest']) for i in range(len(references)) if i not in used]
    return {
        'status': 'run',
        'source': 'NASA GSFC Five Millennium Catalog of Lunar Eclipses, 2001 to 2100 page',
        'creditLine': credit.group(1),
        'creditNote': 'Read from the live copyright page on the retrieval date; the catalogue key page '
                      'states an older acknowledgment, "Eclipse Predictions by Fred Espenak and Jean Meeus '
                      '(NASA\'s GSFC)". Values are stored as facts with the credit, not as a copy of a page.',
        'timeScale': 'The catalogue lists Terrestrial Dynamical Time of greatest eclipse. It is compared '
                     'on that uniform scale (UTC plus TAI-UTC plus 32.184 s, the app\'s own offset), not '
                     'on the catalogue\'s extrapolated delta T.',
        'limits': limits,
        'documents': documents,
        'copyrightPage': copyright_record,
        'cataloguePublication': pdf,
        'unmatchedRows': unmatched,
        'referenceEclipsesWithoutRow': extra,
        'eclipses': entries,
    }


# ---------------------------------------------------------------------------------------------------
# Solar eclipses (plan 19-21). Global events only: no site, no local contact.
# ---------------------------------------------------------------------------------------------------

# The plan names 2026 to 2028. The reference is computed over a wider span so a hybrid and several
# partial eclipses are present (2026 to 2028 holds only annular and total ones), as a check of the
# classification; `inPlanSpan` marks the plan's own years.
SOLAR_SPAN = ('2023-01-01T00:00:00', '2031-12-31T23:59:59')
SOLAR_PLAN_SPAN = SPAN
SOLAR_PLAN_YEARS = (2026, 2027, 2028)

SOLAR_PINNED_PAGES = {
    'catalogue': {
        'url': NASA + 'SEcat5/SE2001-2100.html', 'bytes': 127736,
        'sha256': 'a9c08f5b4b51d5c85ccfa18d8bfccd98ec8a7d93f06e2d40691943b4105acf9e',
        'needs': ['Catalog of Solar Eclipses'],
    },
    'key': {
        'url': NASA + 'SEcat5/SEcatkey.html', 'bytes': 14821,
        'sha256': '714d4d35e9eebf335a5c9c651fd994911a8d1d5f82ebb7a9e7c4e1c59a8b9113',
        'needs': ["the instant when the axis of the Moon's shadow passes closest to Earth's center",
                  'P = Partial Eclipse. A = Annular Eclipse. T = Total Eclipse. H = Hybrid'],
    },
}
USNO_SOLAR = 'https://aa.usno.navy.mil/api/eclipses/solar/year?year='
SOLAR_TYPE_LETTER = {'P': 'partial', 'A': 'annular', 'T': 'total', 'H': 'hybrid'}

SOLAR_ROW = re.compile(
    r'^\s*(\d{5})\s+(-?\d{4})\s+([A-Z][a-z]{2})\s+(\d{2})\s+(\d{2}):(\d{2}):(\d{2})\s+(-?\d+)\s+(-?\d+)\s+(\d+)\s+'
    r'([PATH])([a-z+\-23]?)\s+(\S\S)\s+(-?[\d.]+)\s+([\d.]+)\s+(\d+[NS])\s+(\d+[EW])\s+(\d+)')

# The Moon radius alternatives of the sensitivity run: the IAU 1976 mean radius (1738.0 km over Earth's
# equatorial radius, 0.2725076) and the smaller value solar-eclipse work uses for the umbra (0.2722810).
SOLAR_K_ALTERNATIVES = {'k0.2722810': 0.2722810, 'k0.2725076': 0.2725076}


class SolarShadow:
    """The shadow axis of the Moon through the Sun's centre, in the fundamental plane, at one instant."""

    def __init__(self, rsun_km, earth_km, k, sun_correction='LT+S'):
        self.rsun, self.re, self.k, self.sun_correction = rsun_km, earth_km, k, sun_correction

    def at(self, et):
        moon, _ = spice.spkezr(str(MOON), et, 'J2000', 'NONE', 'EARTH')
        sun, _ = spice.spkezr(str(SUN), et, 'J2000', self.sun_correction, 'EARTH')
        m, s = np.asarray(moon[:3]), np.asarray(sun[:3])
        axis = s - m
        distance = float(np.linalg.norm(axis))
        z = axis / distance
        # Height of the Moon above the fundamental plane (toward the Sun), and the axis's point in it.
        zeta = float(np.dot(m, z))
        point = m - zeta * z
        rm = self.k * self.re
        sin_f1, sin_f2 = (self.rsun + rm) / distance, (self.rsun - rm) / distance
        tan_f1, tan_f2 = sin_f1 / math.sqrt(1 - sin_f1 ** 2), sin_f2 / math.sqrt(1 - sin_f2 ** 2)
        l1 = (zeta * tan_f1 + rm / math.sqrt(1 - sin_f1 ** 2)) / self.re
        l2 = (rm / math.sqrt(1 - sin_f2 ** 2) - zeta * tan_f2) / self.re
        # North in the fundamental plane: the projection of Earth's pole (CSPICE IAU_EARTH, third axis).
        pole = np.asarray(spice.pxform('J2000', 'IAU_EARTH', et))[2]
        east = np.cross(pole, z)
        east /= np.linalg.norm(east)
        north = np.cross(z, east)
        magnitude = float(np.linalg.norm(point)) / self.re
        return {
            'gammaAbs': magnitude, 'gamma': math.copysign(magnitude, float(np.dot(point, north))),
            'penumbra': l1, 'umbra': l2, 'tanF2': tan_f2, 'zeta': zeta,
        }

    def contact_margin(self, et):
        """Positive while the penumbra has not reached Earth (or has left it)."""
        g = self.at(et)
        return g['gammaAbs'] - (1.0 + g['penumbra'])


def classify_solar(gamma_abs, l1, l2, tan_f2):
    """none, partial, annular, total or hybrid at greatest eclipse (Earth taken as a sphere of one radius).

    The umbra or antumbra reaches Earth when gamma is under one plus its radius, central or not. The
    umbral radius at the surface rises by tan(f2) per radius of height above the fundamental plane, and
    the highest point of the central line is sqrt(1 - gamma^2): a negative radius that turns positive
    within that height is a hybrid. Earth's flattening (its polar radius is 0.3 percent smaller) is not
    modelled, so an eclipse within about 0.003 of a limit could be classified differently by NASA.
    """
    if gamma_abs >= 1.0 + l1:
        return 'none'
    if gamma_abs >= 1.0 + abs(l2):
        return 'partial'
    if l2 >= 0:
        return 'total'
    height = math.sqrt(max(0.0, 1.0 - gamma_abs ** 2))
    return 'hybrid' if l2 + height * tan_f2 > 0 else 'annular'


def new_moons(start, end):
    """Every instant the Moon minus Sun ecliptic longitude is 0 degrees (6 hour samples)."""
    def residual(et):
        return wrap180(longitude(MOON, et) - longitude(SUN, et))

    found = []
    step = 6 * 3600.0
    previous_et, previous = start, residual(start)
    for i in range(1, math.ceil((end - start) / step) + 1):
        et = min(start + i * step, end)
        value = residual(et)
        if (previous < 0) != (value < 0) and abs(previous) < 90 and abs(value) < 90:
            found.append(bisect(residual, previous_et, et))
        previous_et, previous = et, value
    return found


def solar_greatest(shadow, centre):
    """Minimum of gamma within 6 hours of the new moon: the sign change of the central difference."""
    half = 30.0

    def slope(et):
        return shadow.at(et + half)['gammaAbs'] - shadow.at(et - half)['gammaAbs']

    left, right = centre - 6 * 3600.0, centre + 6 * 3600.0
    if not (slope(left) < 0 < slope(right)):
        raise SystemExit(f'no single minimum of gamma near {utc(centre)}')
    return bisect(slope, left, right)


def solar_contact(shadow, greatest, direction):
    """Walk outward in 5 minute steps to where the penumbra leaves Earth, then bisect."""
    step = 300.0
    inner = greatest
    for _ in range(int(8 * 3600 / step)):
        outer = inner + direction * step
        if shadow.contact_margin(outer) > 0:
            lo, hi = (outer, inner) if direction < 0 else (inner, outer)
            return bisect(shadow.contact_margin, lo, hi)
        inner = outer
    raise SystemExit(f'no penumbral contact within 8 hours of {utc(greatest)}')


def solar_eclipse_at(shadow, centre):
    greatest = solar_greatest(shadow, centre)
    g = shadow.at(greatest)
    kind = classify_solar(g['gammaAbs'], g['penumbra'], g['umbra'], g['tanF2'])
    if kind == 'none':
        return None
    return {
        'type': kind, 'greatest': greatest, 'gamma': g['gamma'], 'penumbra': g['penumbra'], 'umbra': g['umbra'],
        'p1': solar_contact(shadow, greatest, -1), 'p4': solar_contact(shadow, greatest, +1),
    }


def solar_eclipses(shadow, start, end):
    found = []
    for centre in new_moons(start - 3600.0, end + 3600.0):
        eclipse = solar_eclipse_at(shadow, centre)
        if eclipse is not None and start <= eclipse['greatest'] < end:
            found.append(eclipse)
    return found


def serialise_solar(eclipse):
    year = int(utc(eclipse['greatest'])[:4])
    return {
        'type': eclipse['type'],
        'inPlanSpan': year in SOLAR_PLAN_YEARS,
        'greatestUtc': utc(eclipse['greatest']),
        'gamma': round(eclipse['gamma'], 5),
        'penumbralRadiusEarthRadii': round(eclipse['penumbra'], 5),
        'umbralRadiusEarthRadii': round(eclipse['umbra'], 5),
        'penumbralFirstContactUtc': utc(eclipse['p1']),
        'penumbralLastContactUtc': utc(eclipse['p4']),
    }


def solar_sensitivity(base, start, end, earth_km, sun_km, k):
    """How far the global elements move under another Sun radius, Moon radius or no aberration.

    Nothing here is a convention the owner chose; it records how much each choice the catalogue does
    not publish (or that solar-eclipse work states differently) moves the answers this plan compares.
    """
    variants = {
        'sunRadius696000': SolarShadow(696000.0, earth_km, k),
        'sunWithoutAberration': SolarShadow(sun_km, earth_km, k, sun_correction='LT'),
        **{label: SolarShadow(sun_km, earth_km, alternative) for label, alternative in SOLAR_K_ALTERNATIVES.items()},
    }
    out = {}
    for label, shadow in variants.items():
        other = {round(e['greatest'] / 86400.0): e for e in solar_eclipses(shadow, start, end)}
        worst_greatest = worst_gamma = worst_contact = 0.0
        changes = []
        for eclipse in base:
            twin = other.get(round(eclipse['greatest'] / 86400.0))
            if twin is None:
                changes.append({'greatestUtc': utc(eclipse['greatest']), 'change': 'no eclipse'})
                continue
            if twin['type'] != eclipse['type']:
                changes.append({'greatestUtc': utc(eclipse['greatest']),
                                'change': f"{eclipse['type']} becomes {twin['type']}"})
            worst_greatest = max(worst_greatest, abs(twin['greatest'] - eclipse['greatest']))
            worst_gamma = max(worst_gamma, abs(twin['gamma'] - eclipse['gamma']))
            worst_contact = max(worst_contact, abs(twin['p1'] - eclipse['p1']), abs(twin['p4'] - eclipse['p4']))
        out[label] = {
            'largestGreatestShiftSeconds': round(worst_greatest, 1),
            'largestGammaShift': round(worst_gamma, 5),
            'largestPenumbralContactShiftSeconds': round(worst_contact, 1),
            'classificationChanges': changes,
            'eclipsesFound': len(other),
        }
    return out


def parse_solar_catalogue(body, first_year, last_year):
    rows = []
    for line in html.unescape(re.sub(r'<[^>]+>', '', body.decode('latin-1'))).splitlines():
        match = SOLAR_ROW.match(line)
        if not match:
            continue
        number, year, month, day, hh, mm, ss, delta_t, luna, saros, kind, _sub, _qle, gamma, mag, _lat, _lng, alt = \
            match.groups()
        if not first_year <= int(year) <= last_year:
            continue
        rows.append({
            'catalogueNumber': number, 'date': f'{year} {month} {day}', 'greatestTd': f'{hh}:{mm}:{ss}',
            'deltaTSeconds': int(delta_t), 'type': SOLAR_TYPE_LETTER[kind], 'gamma': float(gamma),
            'magnitude': float(mag),
        })
    return rows


def solar_published(references, enabled):
    """The USNO list and the NASA catalogue against the reference; never fails the generator."""
    limits = {key: LIMITS[key] for key in ('publishedGreatestSeconds', 'publishedGamma')}
    if not enabled:
        return {'status': 'not run', 'reason': 'disabled with --no-published', 'limits': limits}
    nasa = {'status': 'not run', 'reason': 'not attempted'}
    usno = {'status': 'not run', 'reason': 'not attempted'}
    try:
        documents, bodies = {}, {}
        for key, pin in SOLAR_PINNED_PAGES.items():
            body, record = fetch(pin['url'])
            text = page_text(body)
            record['pinnedSha256'], record['pinnedBytes'] = pin['sha256'], pin['bytes']
            record['pinMatches'] = record['sha256'] == pin['sha256'] and record['bytes'] == pin['bytes']
            record['phrasesFound'] = all(phrase in text for phrase in pin['needs'])
            documents[key], bodies[key] = record, body
            if not record['pinMatches'] or not record['phrasesFound']:
                raise ValueError(f"{pin['url']} no longer matches its pin or its stated convention")
        copyright_body, copyright_record = fetch(COPYRIGHT_URL)
        credit = re.search(r'Please credit with "([^"]+)"', page_text(copyright_body))
        if credit is None:
            raise ValueError('the copyright page states no credit line')
        copyright_record['creditLine'] = credit.group(1)
        rows = parse_solar_catalogue(bodies['catalogue'], 2023, 2031)
        entries, used, unmatched = [], set(), []
        for row in rows:
            year, month, day = row['date'].split()
            et = spice.str2et(f"{year} {month.upper()} {day} {row['greatestTd']} TDT")
            match = min(range(len(references)), key=lambda i: abs(references[i]['greatest'] - et))
            if abs(references[match]['greatest'] - et) > 86400.0:
                unmatched.append({'row': row['catalogueNumber'], 'reason': 'no reference eclipse within a day'})
                continue
            used.add(match)
            reference = references[match]
            entries.append({
                **row,
                'greatestUtcAtAppOffset': utc(et),
                'matchedReferenceGreatestUtc': utc(reference['greatest']),
                'referenceMinusPublished': {
                    'greatestSeconds': round(reference['greatest'] - et, 1),
                    'gamma': round(reference['gamma'] - row['gamma'], 5),
                    'typeAgrees': reference['type'] == row['type'],
                },
            })
        nasa = {
            'status': 'run',
            'source': 'NASA GSFC Five Millennium Catalog of Solar Eclipses, 2001 to 2100 page',
            'creditLine': credit.group(1),
            'creditNote': 'Read from the live copyright page on the retrieval date. Values are stored as facts '
                          'with the credit, not as a copy of a page.',
            'timeScale': "The catalogue lists Terrestrial Dynamical Time of greatest eclipse, compared on that "
                         "uniform scale (UTC plus TAI-UTC plus 32.184 s, the app's own offset), not on the "
                         "catalogue's extrapolated delta T.",
            'greatestEclipse': "the instant the axis of the Moon's shadow passes closest to Earth's center (key page)",
            'gamma': "distance of the shadow axis from Earth's center in equatorial radii at that instant (key page)",
            'documents': documents, 'copyrightPage': copyright_record,
            'unmatchedRows': unmatched,
            'referenceEclipsesWithoutRow': [utc(references[i]['greatest']) for i in range(len(references))
                                            if i not in used],
            'eclipses': entries,
        }
    except (urllib.error.URLError, OSError, ValueError) as error:
        nasa = {'status': 'not run', 'reason': f'{type(error).__name__}: {error}'}
    try:
        years, listing = {}, []
        for year in SOLAR_PLAN_YEARS:
            body, record = fetch(f'{USNO_SOLAR}{year}')
            decoded = json.loads(body)
            record['year'] = year
            years[str(year)] = record
            for item in decoded['eclipses_in_year']:
                words = item['event'].split()
                listing.append({'year': item['year'], 'month': item['month'], 'day': item['day'],
                                'event': item['event'], 'type': words[0].lower()})
        compared, missing = [], []
        for entry in listing:
            et = spice.str2et(f"{entry['year']:04d}-{entry['month']:02d}-{entry['day']:02d}T12:00:00")
            match = min(references, key=lambda e: abs(e['greatest'] - et))
            if abs(match['greatest'] - et) > 86400.0:
                missing.append(entry['event'])
                continue
            compared.append({
                **entry, 'referenceGreatestUtc': utc(match['greatest']), 'referenceType': match['type'],
                'dateAgrees': utc(match['greatest'])[:10] == f"{entry['year']:04d}-{entry['month']:02d}-{entry['day']:02d}",
                'typeAgrees': match['type'] == entry['type'],
            })
        in_years = [e for e in references if int(utc(e['greatest'])[:4]) in SOLAR_PLAN_YEARS]
        listed = {c['referenceGreatestUtc'] for c in compared}
        usno = {
            'status': 'run',
            'source': 'USNO Astronomical Applications eclipses/solar/year',
            'note': 'The response carries a date and a type name for each eclipse and no time.',
            'responses': years, 'eclipses': compared, 'listedWithNoReferenceEclipse': missing,
            'referenceEclipsesNotListed': [utc(e['greatest']) for e in in_years if utc(e['greatest']) not in listed],
        }
    except (urllib.error.URLError, OSError, ValueError, KeyError) as error:
        usno = {'status': 'not run', 'reason': f'{type(error).__name__}: {error}'}
    return {'limits': limits, 'nasa': nasa, 'usno': usno}


# --- Local circumstances at a site (plan 19-34) --------------------------------------------------------
#
# Three fixed public places, never a user or device coordinate. The heights are declared model inputs
# (rounded city elevations), not survey values: both implementations take the same number, so any value
# is like-for-like. Published local circumstances for 2026 to 2028 are not available from the USNO API
# (its eclipse service ends in 2024) and none was used.
LOCAL_SITES = (
    {'name': 'Reykjavik', 'latitudeDegrees': 64.1466, 'longitudeDegrees': -21.9426, 'heightMetres': 20.0},
    {'name': 'Madrid', 'latitudeDegrees': 40.4168, 'longitudeDegrees': -3.7038, 'heightMetres': 650.0},
    {'name': 'Sydney', 'latitudeDegrees': -33.8688, 'longitudeDegrees': 151.2093, 'heightMetres': 25.0},
)
# Exclusive end of the app's UTC-as-UT1 Earth-rotation range (JplOperationCoverage.rotationEndUtc).
ROTATION_END_UTC = '2027-05-20T00:00:00'
LIGHT_SPEED_KM_S = 299792.458
# Earth rotation rate from the ERA rate, radians per UT1 second (the diurnal aberration velocity).
EARTH_ROTATION_RATE = 2 * math.pi * 1.00273781191135448 / 86400.0
J2000_JD = 2451545.0


def utc_datetime(et):
    """The UTC calendar instant of an ephemeris time, to the microsecond (CSPICE)."""
    text = spice.et2utc(et, 'ISOC', 6)
    return datetime.strptime(text, '%Y-%m-%dT%H:%M:%S.%f').replace(tzinfo=timezone.utc)


class LocalSky:
    """The Sun and the Moon as seen from one site on Earth, from CSPICE and ERFA.

    Earth orientation is the IAU 2006/2000B chain of ERFA (pfw06 and nut00b into fw2m, ERA and the
    equation of the origins through gst06) with UT1 taken as UTC, the policy the app states, and no polar
    motion. The site is the WGS84 geocentre-to-site vector of erfa.gd2gc. Each body is taken from the
    site's own position at reception time: the light-time delay is iterated on the barycentric states of
    CSPICE spkezr, and CSPICE stelab applies the aberration of the observer's velocity (Earth's plus the
    diurnal one). Nothing here calls the app's reader, its time-scale code or its aberration function.
    """

    def __init__(self, site, rsun_km, earth_km, k):
        self.lat = math.radians(site['latitudeDegrees'])
        self.lon = math.radians(site['longitudeDegrees'])
        self.height = site['heightMetres']
        self.rsun, self.rmoon = rsun_km, k * earth_km
        self.up = np.array([math.cos(self.lat) * math.cos(self.lon), math.cos(self.lat) * math.sin(self.lon),
                            math.sin(self.lat)])
        self.itrs_km = np.asarray(erfa.gd2gc(1, self.lon, self.lat, self.height)) / 1000.0

    def _orientation(self, et):
        utc = utc_datetime(et)
        utb = (utc.replace(tzinfo=None) - datetime(2000, 1, 1, 12)).total_seconds() / 86400.0
        tt = (J2000_JD, spice.unitim(et, 'TDB', 'TT') / 86400.0)
        dpsi, deps = erfa.nut00b(*tt)
        gamb, phib, psib, epsa = erfa.pfw06(*tt)
        rnpb = erfa.fw2m(gamb, phib, psib + dpsi, epsa + deps)
        gast = erfa.gst06(J2000_JD, utb, tt[0], tt[1], rnpb)
        return erfa.rz(gast, rnpb.copy())

    def observe(self, et):
        c2t = self._orientation(et)
        site = c2t.T @ self.itrs_km
        site_velocity = c2t.T @ np.array([-EARTH_ROTATION_RATE * self.itrs_km[1],
                                          EARTH_ROTATION_RATE * self.itrs_km[0], 0.0])
        earth, _ = spice.spkezr('EARTH', et, 'J2000', 'NONE', 'SSB')
        observer = np.asarray(earth[:3]) + site
        velocity = np.asarray(earth[3:6]) + site_velocity
        out = {}
        for name, target in (('sun', SUN), ('moon', MOON)):
            delay = 0.0
            for _ in range(10):
                state, _ = spice.spkezr(str(target), et - delay, 'J2000', 'NONE', 'SSB')
                relative = np.asarray(state[:3]) - observer
                following = float(np.linalg.norm(relative)) / LIGHT_SPEED_KM_S
                if abs(following - delay) <= 1e-9:
                    delay = following
                    break
                delay = following
            apparent = np.asarray(spice.stelab(relative, velocity))
            out[name] = {'distance': float(np.linalg.norm(relative)), 'direction': apparent}
        out['separation'] = spice.vsep(out['sun']['direction'], out['moon']['direction'])
        out['sunRadius'] = math.asin(self.rsun / out['sun']['distance'])
        out['moonRadius'] = math.asin(self.rmoon / out['moon']['distance'])
        local = c2t @ out['sun']['direction']
        out['sunAltitude'] = math.degrees(math.asin(float(np.dot(self.up, local) / np.linalg.norm(local))))
        return out

    def separation(self, et):
        return self.observe(et)['separation']

    def margin(self, et, kind):
        """Separation minus the sum of the radii (outer contacts) or their absolute difference (inner)."""
        o = self.observe(et)
        if kind == 'outer':
            return o['separation'] - (o['sunRadius'] + o['moonRadius'])
        return o['separation'] - abs(o['sunRadius'] - o['moonRadius'])


def lens_obscuration(separation, rsun, rmoon):
    """The fraction of the Sun's disc covered by the Moon's disc (angles in radians)."""
    if separation >= rsun + rmoon:
        return 0.0
    if separation <= abs(rsun - rmoon):
        return 1.0 if rmoon >= rsun else (rmoon / rsun) ** 2
    a = rsun ** 2 * math.acos((separation ** 2 + rsun ** 2 - rmoon ** 2) / (2 * separation * rsun))
    b = rmoon ** 2 * math.acos((separation ** 2 + rmoon ** 2 - rsun ** 2) / (2 * separation * rmoon))
    c = 0.5 * math.sqrt((-separation + rsun + rmoon) * (separation + rsun - rmoon)
                        * (separation - rsun + rmoon) * (separation + rsun + rmoon))
    return (a + b - c) / (math.pi * rsun ** 2)


def local_eclipse(sky, p1, p4):
    """Contacts, maximum and magnitude at one site inside the global penumbral span, or None."""
    pad = 300.0
    left, right = p1 - pad, p4 + pad
    # Unimodal inside the span: the Moon's motion relative to the Sun (about 0.55 degrees an hour)
    # always exceeds the parallax motion of the site (at most about 0.25 degrees an hour).
    step = 120.0
    count = math.ceil((right - left) / step)
    times = [min(left + i * step, right) for i in range(count + 1)]
    values = [sky.separation(t) for t in times]
    index = min(range(len(times)), key=values.__getitem__)
    lo, hi = times[max(index - 1, 0)], times[min(index + 1, len(times) - 1)]
    half = 15.0

    def slope(et):
        return sky.separation(et + half) - sky.separation(et - half)

    if slope(lo) < 0 < slope(hi):
        maximum = bisect(slope, lo, hi)
    else:
        maximum = times[index]
    at_max = sky.observe(maximum)
    if sky.margin(maximum, 'outer') >= 0:
        return {'visible': False,
                'minimumSeparationMinusSumArcsec': round(math.degrees(sky.margin(maximum, 'outer')) * 3600, 1)}
    if sky.margin(left, 'outer') <= 0 or sky.margin(right, 'outer') <= 0:
        raise SystemExit(f'the local eclipse reaches the padded span edge near {utc(maximum)}')
    out = {
        'visible': True,
        'firstContactUtc': utc(bisect(lambda et: sky.margin(et, 'outer'), left, maximum)),
        'maximumUtc': utc(maximum),
        'lastContactUtc': utc(bisect(lambda et: sky.margin(et, 'outer'), maximum, right)),
        'magnitude': round((at_max['sunRadius'] + at_max['moonRadius'] - at_max['separation'])
                           / (2 * at_max['sunRadius']), 5),
        'obscuration': round(lens_obscuration(at_max['separation'], at_max['sunRadius'], at_max['moonRadius']), 5),
        'sunAltitudeAtMaximumDegrees': round(at_max['sunAltitude'], 3),
        'secondContactUtc': None, 'thirdContactUtc': None,
    }
    if sky.margin(maximum, 'inner') < 0:
        out['secondContactUtc'] = utc(bisect(lambda et: sky.margin(et, 'inner'), left, maximum))
        out['thirdContactUtc'] = utc(bisect(lambda et: sky.margin(et, 'inner'), maximum, right))
    return out


def local_section(references, earth_km, sun_km, k):
    """Local circumstances at the fixed public sites for every eclipse before the Earth-rotation end."""
    rotation_end = spice.str2et(ROTATION_END_UTC + 'Z')
    inside = [e for e in references if e['p4'] < rotation_end]
    after = [e for e in references if e['p4'] >= rotation_end]
    skies = {site['name']: LocalSky(site, sun_km, earth_km, k) for site in LOCAL_SITES}
    cases = []
    for eclipse in inside:
        for site in LOCAL_SITES:
            cases.append({'greatestUtc': utc(eclipse['greatest']), 'type': eclipse['type'],
                          'site': site['name'], **local_eclipse(skies[site['name']], eclipse['p1'], eclipse['p4'])})
    return {
        'convention': {
            'decision': 'OQ-6 in 19-OWNER-DECISIONS.md, reused by plan 19-34',
            'bodies': "the Sun's and the Moon's apparent directions from the site: light time to the site and "
                      "the aberration of the observer's velocity (Earth's plus the diurnal one), both for "
                      "CSPICE spkezr, stelab and the iterated delay; geometric (no refraction)",
            'separation': "angle between the two apparent directions (CSPICE vsep)",
            'angularRadii': 'asin(R / d) with the Sun radius and the Moon radius k * Earth equatorial radius '
                            'of the global section, d the distance from the site',
            'contacts': 'C1 and C4: separation equals the sum of the angular radii; C2 and C3: separation '
                        'equals their absolute difference (central sites only); maximum: the separation minimum',
            'magnitude': 'fraction of the Sun diameter covered at the maximum: (rs + rm - separation) / (2 rs)',
            'obscuration': "fraction of the Sun's disc covered at the maximum (lens area)",
            'earthOrientation': 'erfa IAU 2006/2000B (pfw06, nut00b, fw2m, gst06) with UT1 = UTC and no polar '
                                'motion, the policy of docs/astronomy-replacement.md',
            'site': 'WGS84 (erfa.gd2gc) at the declared model height',
            'searchSpan': 'the global penumbral span padded by 5 minutes; the minimum of the separation from '
                          'a 120 s scan then the sign change of its 30 s central difference; contacts bisected '
                          f'to {LIMITS["referenceRefinementSeconds"]} s',
            'limitsAreProposals': False,
        },
        'rotationEndUtc': ROTATION_END_UTC + 'Z',
        'published': {
            'status': 'not available',
            'reason': 'published local circumstances for 2026 to 2028 are not available from the USNO API (its '
                      'eclipse service ends in 2024) and none was used; the local contacts are compared with '
                      'an independent implementation only',
        },
        'sites': list(LOCAL_SITES),
        'beyondEarthRotationEnd': [utc(e['greatest']) for e in after],
        'cases': cases,
    }


def solar_section(earth_km, sun_km, k, published):
    start, end = (spice.str2et(value + 'Z') for value in SOLAR_SPAN)
    shadow = SolarShadow(sun_km, earth_km, k)
    references = solar_eclipses(shadow, start, end)
    return {
        'convention': {
            'decision': 'OQ-6 in 19-OWNER-DECISIONS.md, reused by plan 19-21',
            'axis': "the line through the Moon's centre (geometric, CSPICE NONE) and the Sun's apparent centre "
                    "(light time and annual aberration, CSPICE LT+S), the same two places as the lunar section",
            'gamma': "distance of Earth's centre from the axis in Earth equatorial radii, positive when the axis "
                     "crosses the fundamental plane north of Earth's centre (north is the CSPICE IAU_EARTH pole)",
            'penumbralRadius': 'l1 = (zeta * tan f1 + Rm / cos f1) / Re, sin f1 = (Rs + Rm) / d',
            'umbralRadius': 'l2 = (Rm / cos f2 - zeta * tan f2) / Re, sin f2 = (Rs - Rm) / d; negative is antumbral',
            'greatestEclipse': "the minimum of gamma: the instant the axis passes closest to Earth's centre",
            'penumbralContacts': 'first and last instant gamma = 1 + l1 (the penumbra touches a sphere of one '
                                 'equatorial radius); the global span of the penumbra on Earth',
            'classification': 'none when gamma >= 1 + l1; partial when gamma >= 1 + |l2|; otherwise total when '
                              'l2 >= 0, hybrid when l2 < 0 and l2 + sqrt(1 - gamma^2) * tan f2 > 0, else annular',
            'moonRadiusEarthRadii': k, 'earthEquatorialRadiusKm': earth_km, 'sunRadiusKm': sun_km,
            'earthShape': 'a sphere of one equatorial radius (flattening not modelled)',
            'limitsAreProposals': False,
        },
        'span': {'startUtc': SOLAR_SPAN[0] + 'Z', 'endUtc': SOLAR_SPAN[1] + 'Z',
                 'planYears': list(SOLAR_PLAN_YEARS),
                 'note': 'wider than the plan 2026 to 2028 so a hybrid and partial eclipses are present'},
        'search': (f'new moons from 6 hour samples of the wrapped Moon minus Sun ECLIPJ2000 longitude; greatest '
                   f'eclipse as the sign change of the central difference (30 s) of gamma within 6 hours of the '
                   f'new moon; penumbral contacts by walking outward in 5 minute steps and bisecting to '
                   f'{LIMITS["referenceRefinementSeconds"]} s'),
        'eclipses': [serialise_solar(e) for e in references],
        'sensitivity': solar_sensitivity(references, start, end, earth_km, sun_km, k),
        'published': solar_published(references, published),
        'localCircumstances': local_section(references, earth_km, sun_km, k),
    }


def read_radii(earth_expected, sun_expected):
    """Earth's equatorial radius and the Sun's radius as the furnished PCK holds them."""
    earth = spice.bodvrd('EARTH', 'RADII', 3)[1][0]
    sun = spice.bodvrd('SUN', 'RADII', 3)[1][0]
    if earth != earth_expected or sun != sun_expected:
        raise SystemExit(f'the furnished PCK radii differ from the declared convention: {earth}, {sun}')
    return earth, sun


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ('kernel', 'lsk', 'pck'):
        parser.add_argument(key, type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--no-published', action='store_true', help='skip the NASA catalogue (no network)')
    parser.add_argument('--solar-only', action='store_true',
                        help='keep every section of an existing output and rewrite only solarEclipses and the limits')
    parser.add_argument('--local-only', action='store_true',
                        help='keep every section of an existing output (no network) and rewrite only '
                             'solarEclipses.localCircumstances and the limits')
    parser.add_argument('--catalogue-pdf', type=Path,
                        help='the NASA/TP-2009-214173 PDF; verifies its pin and the k statement with pdftotext')
    args = parser.parse_args()
    toolkit = (spice.__version__, spice.tkvrsn('TOOLKIT'))
    if toolkit != EXPECTED_TOOLKIT:
        raise SystemExit(f'unexpected reference toolkit: {toolkit}')
    for key in ('kernel', 'lsk', 'pck'):
        require_pinned(SOURCES[key], getattr(args, key))
        spice.furnsh(str(getattr(args, key)))
    earth_km, sun_km = read_radii(CONVENTION['earthEquatorialRadiusKm'], CONVENTION['sunRadiusKm'])
    k = CONVENTION['moonRadiusEarthRadii']
    start, end = (spice.str2et(value + 'Z') for value in SPAN)
    if args.local_only:
        fixture = json.loads(args.output.read_text(encoding='utf-8'))
        if fixture.get('schema') != 'astr-events-eclipse-reference-1' or 'solarEclipses' not in fixture:
            raise SystemExit('--local-only needs an existing fixture with a solarEclipses section')
        solar_start, solar_end = (spice.str2et(value + 'Z') for value in SOLAR_SPAN)
        references = solar_eclipses(SolarShadow(sun_km, earth_km, k), solar_start, solar_end)
        fixture['limits'] = {**fixture['limits'], **LIMITS}
        fixture['solarEclipses']['localCircumstances'] = local_section(references, earth_km, sun_km, k)
        args.output.write_text(json.dumps(fixture, indent=2) + '\n', encoding='utf-8')
        return
    if args.solar_only:
        fixture = json.loads(args.output.read_text(encoding='utf-8'))
        if fixture.get('schema') != 'astr-events-eclipse-reference-1':
            raise SystemExit('--solar-only needs an existing fixture of schema astr-events-eclipse-reference-1')
        fixture['limits'] = {**fixture['limits'], **LIMITS}
        fixture['solarEclipses'] = solar_section(earth_km, sun_km, k, not args.no_published)
        args.output.write_text(json.dumps(fixture, indent=2) + '\n', encoding='utf-8')
        return
    shadow = Shadow(sun_km, earth_km, k, **DANJON)
    references = eclipses(shadow, start, end)
    fixture = {
        'schema': 'astr-events-eclipse-reference-1',
        'limits': LIMITS,
        'convention': CONVENTION,
        'reference': {
            'toolkit': EXPECTED_TOOLKIT[1], 'spiceypy': EXPECTED_TOOLKIT[0],
            'python': platform.python_version(), 'numpy': np.__version__,
            'model': ('CSPICE spkezr, observer EARTH, frame J2000, Sun with light-time and stellar aberration '
                      'correction (LT+S), Moon geometric (NONE); no site, no coordinate'),
            'span': {'startUtc': SPAN[0] + 'Z', 'endUtc': SPAN[1] + 'Z'},
            'search': (f'full moons from 6 hour samples of the wrapped Moon minus Sun ECLIPJ2000 longitude minus '
                       f'180 degrees; greatest eclipse as the sign change of the central difference (30 s) of the '
                       f'angular axis distance within 4 hours of the full moon; contacts by walking outward in '
                       f'5 minute steps and bisecting to {LIMITS["referenceRefinementSeconds"]} s'),
        },
        'kernels': {
            key: {
                'name': SOURCES[key]['url'].rsplit('/', 1)[1], 'url': SOURCES[key]['url'],
                'bytes': SOURCES[key]['bytes'], 'sha256': SOURCES[key]['sha256'],
            }
            for key in ('kernel', 'lsk', 'pck')
        },
        'lunarEclipses': [serialise(e) for e in references],
        'conventionSensitivity': sensitivity(references, start, end, earth_km, k),
        'published': published_section(references, not args.no_published, args.catalogue_pdf),
        'solarEclipses': solar_section(earth_km, sun_km, k, not args.no_published),
    }
    args.output.write_text(json.dumps(fixture, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
