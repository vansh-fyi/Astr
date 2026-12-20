#!/usr/bin/env python3
"""Independent controls for ISS viewing intervals (Phase 17, plan 05, ISS-03).

Three kinds of case. The app's Dart classifier replays all of them; the web
port replays the first two.

  signals    station, shadow and Sun values given as simple functions of time
  orbit      a made-up circular orbit and Sun on Earth-fixed axes
  reference  real SGP4 element sets and the DE442s Sun: CSPICE evsgp4 and
             spkpos, ERFA gmst82 for the station and c2t06a for the Sun

The shadow test is a ray from the station to the far limb of the solar disc,
not the app's angle formula. Intervals come from sampling the combined
condition and bisecting, not from the app's search.

  python3 scripts/ephemeris/generate_iss_visibility_reference.py
  python3 scripts/ephemeris/generate_iss_visibility_reference.py --check

Signals and orbit cases use the standard library alone. Reference cases need the
pinned wheels of scripts/ephemeris/requirements.txt, the bundled DE442s and the
pinned leap second kernel; --check says so when it cannot recompute them.
Validation tooling only; nothing here ships in the app. It sends nothing over
the network.
"""
import argparse
import datetime
import importlib.util
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / 'test/fixtures/ephemeris/iss_visibility.json'
PHASE16 = ROOT / 'test/fixtures/ephemeris/satellite_pass_reference.json'
KERNEL = ROOT / 'assets/ephemeris/de442s.bsp'
KERNEL_SHA256 = '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c'

# The product rules (D-11, D-12) and the shadow model, as docs/catalogue-spec.md
# section 9 states them.
POLICY = {
    'minimumPeakAltitudeDegrees': 10.0,
    'darkSunAltitudeDegrees': -6.0,
    'earthRadiusKm': 6378.137,
    'sunRadiusKm': 695700.0,
    'sweepSeconds': 30.0,
    'crossingPrecisionSeconds': 0.001,
}

# Fixed before any comparison (docs/catalogue-spec.md, section 9).
TOLERANCE = {
    'syntheticSeconds': 0.05,
    'referenceSeconds': 1.0,
    'altitudeDegrees': 0.01,
    'azimuthDegrees': 0.1,
    'sunDirectionDegrees': 0.01,
    'stationKm': 0.01,
}

UTC = datetime.timezone.utc
REASONS = {
    'veryLow': 'Very low',
    'inEarthShadow': 'ISS in Earth\u2019s shadow',
    'skyTooBright': 'Sky too bright',
    'noOverlap': 'Sunlight and darkness do not overlap',
}


def stamp(utc):
    utc += datetime.timedelta(microseconds=500)
    return utc.strftime('%Y-%m-%dT%H:%M:%S.') + f'{utc.microsecond // 1000:03d}Z'


def parse(text):
    return datetime.datetime.strptime(text, '%Y-%m-%dT%H:%M:%S.%fZ').replace(tzinfo=UTC)


def clock(utc):
    return (utc + datetime.timedelta(milliseconds=500)).strftime('%H:%M:%S UTC')


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def sub(a, b):
    return [x - y for x, y in zip(a, b)]


def unit(a):
    length = math.sqrt(dot(a, a))
    return [x / length for x in a]


def sunlit(station, sun):
    """Whether a ray from the station reaches the far limb of the solar disc."""
    to_sun = unit(sub(sun, station))
    to_earth = unit([-x for x in station])
    across = sub(to_earth, [dot(to_earth, to_sun) * x for x in to_sun])
    if dot(across, across) < 1e-20:
        return False
    away = [-x for x in unit(across)]
    limb = [s + POLICY['sunRadiusKm'] * w for s, w in zip(sun, away)]
    ray = unit(sub(limb, station))
    nearest = max(0.0, -dot(station, ray))
    closest = [s + nearest * r for s, r in zip(station, ray)]
    return math.sqrt(dot(closest, closest)) > POLICY['earthRadiusKm']


class Observer:
    """A WGS84 site with its own east, north and up."""

    def __init__(self, latitude, longitude, height):
        lat, lon = math.radians(latitude), math.radians(longitude)
        a, f = 6378.137, 1 / 298.257223563
        e2 = f * (2 - f)
        n = a / math.sqrt(1 - e2 * math.sin(lat) ** 2)
        h = height / 1000.0
        self.km = [(n + h) * math.cos(lat) * math.cos(lon), (n + h) * math.cos(lat) * math.sin(lon),
                   (n * (1 - e2) + h) * math.sin(lat)]
        self.east = [-math.sin(lon), math.cos(lon), 0.0]
        self.north = [-math.sin(lat) * math.cos(lon), -math.sin(lat) * math.sin(lon), math.cos(lat)]
        self.up = [math.cos(lat) * math.cos(lon), math.cos(lat) * math.sin(lon), math.sin(lat)]

    def look(self, point):
        relative = sub(point, self.km)
        distance = math.sqrt(dot(relative, relative))
        return (math.degrees(math.asin(max(-1.0, min(1.0, dot(self.up, relative) / distance)))),
                math.degrees(math.atan2(dot(self.east, relative), dot(self.north, relative))) % 360.0,
                distance)


# --- Classification, written apart from the app ---------------------------

def bisect(holds, a, b, at_a):
    while b - a > 1e-4:
        middle = (a + b) / 2
        if holds(middle) == at_a:
            a = middle
        else:
            b = middle
    return (a + b) / 2


def stretches(holds, a, b, step):
    """Where holds(seconds) is true between a and b, by sampling and bisection."""
    count = max(1, int(math.ceil((b - a) / step)))
    times = [a + (b - a) * i / count for i in range(count + 1)]
    found, inside, start = [], holds(a), a
    for before, after in zip(times, times[1:]):
        if holds(after) != inside:
            change = bisect(holds, before, after, inside)
            if inside:
                found.append((start, change))
            else:
                start = change
            inside = not inside
    if inside:
        found.append((start, b))
    return found


def classify(origin, window_seconds, geometric, lit, dark, look, step):
    """geometric: rise, peak, set in seconds (rise and set may be None) and peakAltitude."""
    at = lambda t: origin + datetime.timedelta(seconds=t)
    if geometric['peakAltitude'] < POLICY['minimumPeakAltitudeDegrees']:
        return {'class': 'notLikely', 'reasons': ['veryLow'], 'intervals': []}
    if lit is None or dark is None:
        return {'class': 'unknown', 'reasons': [], 'intervals': []}
    a = 0.0 if geometric['rise'] is None else geometric['rise']
    b = window_seconds if geometric['set'] is None else geometric['set']
    intervals = []
    for begin, finish in stretches(lambda t: lit(t) and dark(t), a, b, step):
        if finish - begin <= POLICY['crossingPrecisionSeconds']:
            continue
        candidates = [begin, finish]
        if begin < geometric['peak'] < finish:
            candidates.append(geometric['peak'])
        peak = max(candidates, key=lambda t: look(t)[0])
        unknown_start = geometric['rise'] is None and begin - a < 1e-3
        unknown_end = geometric['set'] is None and b - finish < 1e-3
        intervals.append({
            'startUtc': None if unknown_start else stamp(at(begin)),
            'startAzimuth': None if unknown_start else round(look(begin)[1], 6),
            'peakUtc': stamp(at(peak)), 'peakAltitude': round(look(peak)[0], 6), 'peakAzimuth': round(look(peak)[1], 6),
            'endUtc': None if unknown_end else stamp(at(finish)),
            'endAzimuth': None if unknown_end else round(look(finish)[1], 6),
        })
    if intervals:
        return {'class': 'likely', 'reasons': [], 'intervals': intervals}
    ever_lit = bool(stretches(lit, a, b, step))
    ever_dark = bool(stretches(dark, a, b, step))
    reasons = []
    if not ever_lit:
        reasons.append('inEarthShadow')
    if not ever_dark:
        reasons.append('skyTooBright')
    if ever_lit and ever_dark:
        reasons.append('noOverlap')
    return {'class': 'notLikely', 'reasons': reasons, 'intervals': []}


def reading(pass_json, visibility):
    """The readout both examples draw from a pass and its visibility."""
    show = lambda value: None if value is None else clock(parse(value))
    # Rounded down, so a pass under 10 degrees never reads 10.0.
    degrees = lambda value: f"{math.floor(value * 10) / 10:.1f}\u00b0"
    altitude = ('Maximum altitude', degrees(pass_json['peakAltitudeDegrees']))
    if visibility['class'] == 'likely':
        first = visibility['intervals'][0]
        values = [('Viewing starts', show(first['startUtc'])), ('Viewing peak', show(first['peakUtc'])),
                  ('Viewing ends', show(first['endUtc'])),
                  # The viewing interval may lie far below the pass maximum.
                  ('Highest while viewing', degrees(first['peakAltitude'])), altitude]
        note = ['Likely visible']
        if first['startUtc'] is None:
            note.append('In progress at window start')
        if first['endUtc'] is None:
            note.append('Continues beyond predictions')
        if len(visibility['intervals']) > 1:
            note.append(f"{len(visibility['intervals'])} viewing periods")
        note.append('Brightness unknown')
    else:
        values = [('Pass starts', show(pass_json['riseUtc'])), ('Peak', show(pass_json['peakUtc'])),
                  ('Pass ends', show(pass_json['setUtc'])), altitude]
        note = ['Visibility unknown'] if visibility['class'] == 'unknown' \
            else [REASONS[r] for r in visibility['reasons']]
    return {'values': [{'label': label, 'value': value} for label, value in values], 'note': ' \u00b7 '.join(note)}


# --- Signals cases ---------------------------------------------------------

def tents(signal):
    """The highest of several tents; a slope of 0 is a constant."""
    return lambda t: max(x['peak'] - x['slope'] * abs(t - x['at']) for x in signal)


def tent(peak, at, slope):
    return {'peak': peak, 'at': at, 'slope': slope}


ALWAYS = [tent(5.0, 0.0, 0.0)]
NIGHT = [tent(-12.0, 0.0, 0.0)]


def line(at_zero, per_second):
    """A straight line, as one side of a tent far outside every window."""
    far = 1e4
    centre = far if per_second > 0 else -far
    return [tent(round(at_zero + per_second * centre, 9), centre, abs(per_second))]


def signal_case(key, label, sunlit_signal=ALWAYS, sun_signal=NIGHT, peak=45.0, rise=60.0, set_=360.0,
                window=600.0, top=210.0, show=True):
    origin = datetime.datetime(2026, 12, 20, 18, 0, tzinfo=UTC)
    at = lambda t: None if t is None else stamp(origin + datetime.timedelta(seconds=t))
    slope = round(peak / 150.0, 9)
    look = lambda t: (peak - slope * abs(t - top), (200.0 + 0.5 * t) % 360.0, 0.0)
    pass_json = {'riseUtc': at(rise), 'peakUtc': at(top), 'setUtc': at(set_), 'peakAltitudeDegrees': peak}
    lit = None if sunlit_signal is None else (lambda t: tents(sunlit_signal)(t) > 0)
    dark = None if sun_signal is None else (lambda t: tents(sun_signal)(t) <= POLICY['darkSunAltitudeDegrees'])
    expected = classify(origin, window, {'rise': rise, 'peak': top, 'set': set_, 'peakAltitude': peak},
                        lit, dark, look, step=0.25)
    return {
        'key': key, 'label': label, 'kind': 'signals', 'show': show,
        'window': {'fromUtc': at(0.0), 'untilUtc': at(window)},
        'pass': pass_json,
        'station': {'altitude': [tent(peak, top, slope)], 'azimuthAtStartDegrees': 200.0, 'azimuthPerSecond': 0.5},
        'sunlit': sunlit_signal, 'sun': sun_signal,
        'expected': expected, 'reading': reading(pass_json, expected),
    }


def signal_cases():
    constant = lambda value: [tent(value, 0.0, 0.0)]
    # Centres sit off the whole second, so no readout falls on a rounding edge.
    return [
        signal_case('likely', 'Lit and dark throughout'),
        signal_case('short', 'Sunlit for four seconds', sunlit_signal=[tent(0.5, 107.3, 0.25)]),
        signal_case('two-periods', 'Two viewing periods',
                    sunlit_signal=[tent(20.0, 90.3, 0.5), tent(20.0, 320.3, 0.5)]),
        signal_case('no-overlap', 'Dark only after the shadow', sunlit_signal=line(8.0, -0.05),
                    sun_signal=line(6.5, -0.05)),
        signal_case('shadow-and-day', 'Daylight, in shadow', sunlit_signal=constant(-5.0), sun_signal=constant(10.0)),
        signal_case('very-low', 'Highest point just under 10\u00b0', peak=9.999999),
        signal_case('ten-degrees', 'Highest point exactly 10\u00b0', peak=10.0, show=False),
        signal_case('sun-at-limit', 'Sun exactly at \u22126\u00b0', sun_signal=constant(-6.0), show=False),
        signal_case('sun-above-limit', 'Sun just above \u22126\u00b0', sun_signal=constant(-5.999999), show=False),
        signal_case('sun-below-limit', 'Sun just below \u22126\u00b0', sun_signal=constant(-6.000001), show=False),
        signal_case('disc-touching', 'Solar disc just hidden', sunlit_signal=constant(0.0), show=False),
        signal_case('disc-showing', 'Solar disc just showing', sunlit_signal=constant(1e-9), show=False),
        signal_case('clipped-both', 'Cut off at both ends', rise=None, set_=None),
        signal_case('clipped-start', 'Window opens before viewing', rise=None, sunlit_signal=line(-6.0, 0.05),
                    show=False),
        signal_case('sun-unknown', 'Sun not available', sun_signal=None),
    ]


# --- Orbit cases -----------------------------------------------------------

ORIGIN = datetime.datetime(2026, 12, 20, 18, 0, tzinfo=UTC)
SITE = {'latitude': 40.0, 'longitude': 0.0, 'heightMetres': 0.0}
ORBIT = {'radiusKm': 6798.137, 'inclinationDegrees': 51.6, 'nodeDegrees': -41.7, 'argumentDegrees': 26.0,
         'degreesPerSecond': 0.064583}


def orbit_position(orbit, t):
    u = math.radians(orbit['argumentDegrees'] + orbit['degreesPerSecond'] * t)
    node, inclination, radius = math.radians(orbit['nodeDegrees']), math.radians(orbit['inclinationDegrees']), orbit['radiusKm']
    return [radius * (math.cos(node) * math.cos(u) - math.sin(node) * math.sin(u) * math.cos(inclination)),
            radius * (math.sin(node) * math.cos(u) + math.cos(node) * math.sin(u) * math.cos(inclination)),
            radius * math.sin(u) * math.sin(inclination)]


def sun_position(sun, t):
    declination = math.radians(sun['declinationDegrees'])
    longitude = math.radians(sun['longitudeDegrees'] + sun['longitudeDegreesPerSecond'] * t)
    distance = sun['distanceKm']
    return [distance * math.cos(declination) * math.cos(longitude),
            distance * math.cos(declination) * math.sin(longitude), distance * math.sin(declination)]


def december_sun(longitude):
    return {'distanceKm': 147100000.0, 'declinationDegrees': -23.4, 'longitudeDegrees': longitude,
            'longitudeDegreesPerSecond': -0.004166667}


def geometry(look, window):
    """The one pass above the horizon inside the window."""
    above = stretches(lambda t: look(t)[0] > 0, 0.0, window, 0.25)
    assert len(above) == 1, above
    a, b = above[0]
    low, high = a, b
    while high - low > 1e-4:
        third = (high - low) / 3
        if look(low + third)[0] < look(high - third)[0]:
            low += third
        else:
            high -= third
    top = (low + high) / 2
    return {'rise': None if a <= 0 else a, 'peak': top, 'set': None if b >= window else b,
            'peakAltitude': look(top)[0]}


def orbit_case(key, label, sun_longitude, orbit=ORBIT, window=900.0):
    observer = Observer(SITE['latitude'], SITE['longitude'], SITE['heightMetres'])
    sun = december_sun(sun_longitude)
    look = lambda t: observer.look(orbit_position(orbit, t))
    found = geometry(look, window)
    at = lambda t: None if t is None else stamp(ORIGIN + datetime.timedelta(seconds=t))
    pass_json = {'riseUtc': at(found['rise']), 'peakUtc': at(found['peak']), 'setUtc': at(found['set']),
                 'peakAltitudeDegrees': round(found['peakAltitude'], 9)}
    lit = lambda t: sunlit(orbit_position(orbit, t), sun_position(sun, t))
    dark = lambda t: observer.look(sun_position(sun, t))[0] <= POLICY['darkSunAltitudeDegrees']
    expected = classify(ORIGIN, window, found, lit, dark, look, step=0.25)
    return {
        'key': key, 'label': label, 'kind': 'orbit', 'show': True,
        'window': {'fromUtc': at(0.0), 'untilUtc': at(window)},
        'pass': pass_json, 'observer': SITE, 'orbit': orbit, 'sun': sun,
        'expected': expected, 'reading': reading(pass_json, expected),
    }


def orbit_cases():
    return [
        orbit_case('orbit-evening', 'Evening pass ending in shadow', -100.0),
        orbit_case('orbit-morning', 'Morning pass leaving shadow', 100.0),
        # Lit only while under 10 degrees, long before the geometric peak.
        orbit_case('orbit-lit-low', 'Sunlit only near the horizon', -115.0),
        orbit_case('orbit-midnight', 'Midnight pass in shadow', 180.0),
        orbit_case('orbit-noon', 'Noon pass', 0.0),
        # Evening twilight: the sky turns dark late in the pass, then the shadow ends it.
        orbit_case('orbit-twilight', 'Twilight, then shadow', -75.0),
    ]


# --- Reference cases -------------------------------------------------------

def reference_available():
    return all(importlib.util.find_spec(name) for name in ('erfa', 'spiceypy'))


def reference_cases():
    import erfa
    import spiceypy

    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import generate_satellite_reference as phase16

    spiceypy.furnsh(str(phase16.pinned(phase16.LSK, phase16.LSK_SHA256)))
    spiceypy.furnsh(str(phase16.pinned(KERNEL, KERNEL_SHA256)))

    def sun_fixed(utc):
        et = spiceypy.str2et(utc.strftime('%Y-%m-%dT%H:%M:%S.%f'))
        position, _ = spiceypy.spkpos('10', et, 'J2000', 'LT+S', '399')
        day0, day = erfa.cal2jd(utc.year, utc.month, utc.day)
        fraction = (utc - utc.replace(hour=0, minute=0, second=0, microsecond=0)).total_seconds() / 86400.0
        ut = float(day0 + day), fraction
        tai = erfa.utctai(*ut)
        tt = erfa.taitt(*tai)
        matrix = erfa.c2t06a(float(tt[0]), float(tt[1]), ut[0], ut[1], 0.0, 0.0)
        return [sum(float(matrix[i][j]) * float(position[j]) for j in range(3)) for i in range(3)]

    def build(key, label, elements, coordinates, start, end, passes):
        orbit = phase16.Orbit(elements)
        observer = Observer(*coordinates)
        window = (end - start).total_seconds()
        at = lambda t: start + datetime.timedelta(seconds=t)
        station = lambda t: list(phase16.earth_fixed(orbit.state(at(t))[0:3], at(t)))
        look = lambda t: observer.look(station(t))
        lit = lambda t: sunlit(station(t), sun_fixed(at(t)))
        dark = lambda t: observer.look(sun_fixed(at(t)))[0] <= POLICY['darkSunAltitudeDegrees']
        seconds = lambda text: None if text is None else (parse(text) - start).total_seconds()
        results = []
        for found in passes:
            geometric = {'rise': seconds(found['rise']), 'peak': seconds(found['peak']), 'set': seconds(found['set']),
                         'peakAltitude': found['peakAltitude']}
            results.append(classify(start, window, geometric, lit, dark, look, step=0.5))
        samples = []
        for i in range(5):
            utc = start + (end - start) * i / 4
            samples.append({'utc': stamp(utc),
                            'stationKm': [round(v, 6) for v in phase16.earth_fixed(orbit.state(utc)[0:3], utc)],
                            'sunKm': [round(v, 3) for v in sun_fixed(utc)]})
        counts = {}
        for r in results:
            name = r['class'] if r['class'] == 'likely' else '+'.join(r['reasons'])
            counts[name] = counts.get(name, 0) + 1
        print(f'{key}: {len(results)} passes, {counts}')
        return {'key': key, 'label': label, 'kind': 'reference', 'elements': elements,
                'observer': {'latitude': coordinates[0], 'longitude': coordinates[1], 'heightMetres': coordinates[2]},
                'window': {'fromUtc': stamp(start), 'untilUtc': stamp(end)},
                'samples': samples, 'expected': results}

    held = next(c for c in json.loads(PHASE16.read_text())['cases'] if c['name'] == 'near-earth-06251')
    site = held['site']
    out = [build('phase16-06251-greenwich', 'Vallado 06251 at Greenwich, the Phase 16 passes', held['elements'],
                 (site['latitude'], site['longitude'], site['heightMetres']), parse(held['start']), parse(held['end']),
                 held['passes'])]

    start = datetime.datetime(2026, 12, 19, tzinfo=UTC)
    end = start + datetime.timedelta(days=3)
    for key, label, node, coordinates in (
            ('synthetic-greenwich', 'Made-up 51.6 degree orbit at Greenwich', 120.0, phase16.GREENWICH),
            ('synthetic-sydney', 'Made-up 51.6 degree orbit at Sydney', 250.0, phase16.SYDNEY)):
        elements = phase16.synthetic(node)
        found = phase16.passes(phase16.Orbit(elements), phase16.Site(*coordinates), start, end)
        out.append(build(key, label, elements, coordinates, start, end, found))
    return out


def document(reference):
    return {
        'generator': 'scripts/ephemeris/generate_iss_visibility_reference.py',
        'notice': 'Synthetic and published inputs. These are controls of a calculation, not observations of the sky.',
        'policy': POLICY, 'tolerance': TOLERANCE,
        'cases': signal_cases() + orbit_cases(),
        'reference': reference,
    }


def render(value):
    return json.dumps(value, indent=1, ensure_ascii=False) + '\n'


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--check', action='store_true')
    check = parser.parse_args().check
    if not check:
        if not reference_available():
            sys.exit('The reference cases need erfa and spiceypy (scripts/ephemeris/requirements.txt)')
        FIXTURE.write_text(render(document(reference_cases())), encoding='utf-8')
        print(f'Wrote {FIXTURE.relative_to(ROOT)}')
        return
    held = FIXTURE.read_text(encoding='utf-8')
    recompute = reference_available()
    built = render(document(reference_cases() if recompute else json.loads(held)['reference']))
    if built != held:
        sys.exit(f'{FIXTURE.relative_to(ROOT)} differs from what this script computes')
    print(f'{len(signal_cases() + orbit_cases())} signal and orbit cases match')
    print('Reference cases recomputed and matching' if recompute
          else 'Reference cases NOT recomputed: erfa and spiceypy are not installed here')


if __name__ == '__main__':
    main()
