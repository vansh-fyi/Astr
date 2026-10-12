"""Estimates the angle between a planet's centre and its system barycentre, seen
from Earth, to justify using DE442s barycentres for Mars to Pluto.

Estimate (triangle inequality on mean orbits): |centre - barycentre| =
|sum m_i r_i| / M_sys <= sum (GM_i / GM_sys) a_i (1 + e_i), with the mass of
unlisted moons at the farthest listed apocentre. JPL's elements are mean
elements, so real distances can exceed a(1 + e) slightly: measured offsets for
Neptune and Pluto exceed the estimate by about 0.25 %. A 10 % margin is
therefore applied. Divided by the minimum Earth distance over 1990-2100 from
DE442s. Where a centre kernel is supplied, the offset is measured directly and
takes precedence. Validation only; no satellite kernel ships in the app.
"""
import hashlib
import html
import json
import math
import re
import sys

import spiceypy as spice

PINNED = {
    'kernel': '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c',
    'gm': '924ddf4fb9ead9fe8a1aa55780bcabde40b09d00065d58226e24b68d8092f140',
    'elements': 'b4e9643bb27a4b6cd656f2b8fabb99f5f446cbf1a55f1ec5e995fdc4e320ecb8',
}
URLS = {
    'kernel': 'https://naif.jpl.nasa.gov/pub/naif/generic_kernels/spk/planets/de442s.bsp',
    'gm': 'https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/gm_de440.tpc',
    'elements': 'https://ssd.jpl.nasa.gov/sats/elem/sep.html',
}
CENTRE_KERNELS = {4: 'mar099s.bsp', 8: 'nep097.bsp', 9: 'plu060.bsp'}
DISPLAY_TARGET_ARCSEC = 60.0
MARGIN = 1.10


def sha(path):
    return hashlib.sha256(open(path, 'rb').read()).hexdigest()


def elements(path):
    out = {}
    for row in re.findall(r'<tr[^>]*>(.*?)</tr>', open(path).read(), re.S):
        cells = [html.unescape(re.sub('<[^>]+>', '', c)).strip()
                 for c in re.findall(r'<t[dh][^>]*>(.*?)</t[dh]>', row, re.S)]
        if len(cells) > 3 and cells[1].isdigit():
            out[int(cells[1])] = (float(cells[2]), float(cells[3]))
    return out


def main(kernel, gm_path, elem_path, out_path, centre_paths):
    for key, path in (('kernel', kernel), ('gm', gm_path), ('elements', elem_path)):
        if sha(path) != PINNED[key]:
            raise SystemExit(f'{key} hash mismatch: {path}')
    spice.furnsh(kernel)
    spice.furnsh(gm_path)
    elems = elements(elem_path)
    # TDB seconds from J2000 for 1990-01-01 and 2100-01-01 (JD 2447892.5 and 2488069.5).
    start, end = (2447892.5 - 2451545.0) * 86400, (2488069.5 - 2451545.0) * 86400
    results = {}
    for system in range(4, 10):
        gm_sys = spice.bodvrd(str(system), 'GM', 1)[1][0]
        gm_planet = spice.bodvrd(str(system * 100 + 99), 'GM', 1)[1][0]
        moons = [code for code in elems if code // 100 == system and code % 100 != 99]
        listed = 0.0
        bound_km = 0.0
        apo_max = 0.0
        for code in moons:
            a, e = elems[code]
            apo_max = max(apo_max, a * (1 + e))
            try:
                gm = spice.bodvrd(str(code), 'GM', 1)[1][0]
            except spice.stypes.SpiceyError:
                continue
            listed += gm
            bound_km += gm / gm_sys * a * (1 + e)
        residual = max(0.0, gm_sys - gm_planet - listed)
        bound_km += residual / gm_sys * apo_max
        dmin = min(spice.vnorm(spice.spkpos(str(system), et, 'J2000', 'NONE', '399')[0])
                   for et in [start + i * 86400.0 for i in range(int((end - start) / 86400) + 1)])
        entry = {'systemGm': gm_sys, 'planetGm': gm_planet, 'listedMoonGm': listed,
                 'unlistedMoonGm': residual, 'farthestApocentreKm': apo_max,
                 'estimateOffsetKm': bound_km, 'estimateWithMarginKm': bound_km * MARGIN,
                 'minEarthDistanceKm': dmin,
                 'estimateWithMarginArcsec': math.degrees(bound_km * MARGIN / dmin) * 3600}
        if system in centre_paths:
            path = centre_paths[system]
            spice.furnsh(path)
            cov = spice.spkcov(path, system * 100 + 99)
            lo, hi = max(spice.wnfetd(cov, 0)[0], start), min(spice.wnfetd(cov, spice.wncard(cov) - 1)[1], end)
            measured = max(spice.vnorm(spice.spkpos(str(system * 100 + 99), et, 'J2000', 'NONE', str(system))[0])
                           for et in [lo + i * 3600.0 * 6 for i in range(int((hi - lo) / 21600))])
            entry['measured'] = {'file': CENTRE_KERNELS[system], 'sha256': sha(path),
                                 'span': [spice.etcal(lo), spice.etcal(hi)],
                                 'maxOffsetKm': float(measured), 'maxArcsecAtMinDistance': math.degrees(measured / dmin) * 3600,
                                 'withinEstimate': bool(measured <= bound_km),
                                 'withinMargin': bool(measured <= bound_km * MARGIN)}
        results[str(system)] = entry
    result = {'sources': {k: {'sha256': PINNED[k], 'url': URLS[k]} for k in PINNED},
              'reference': {'spiceypy': spice.__version__, 'toolkit': spice.tkvrsn('TOOLKIT')},
              'method': __doc__.strip(), 'displayTargetArcsec': DISPLAY_TARGET_ARCSEC,
              'systems': results,
              'margin': MARGIN,
              'maxArcsec': max(r['measured']['maxArcsecAtMinDistance'] if 'measured' in r
                               else r['estimateWithMarginArcsec'] for r in results.values())}
    with open(out_path, 'w') as out:
        json.dump(result, out, indent=2)
        out.write('\n')


if __name__ == '__main__':
    if len(sys.argv) < 5:
        raise SystemExit('usage: bound_planet_barycentres.py KERNEL GM ELEMENTS OUT [SYSTEM=CENTRE_KERNEL ...]')
    centres = {int(k): v for k, v in (arg.split('=', 1) for arg in sys.argv[5:])}
    main(sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], centres)
