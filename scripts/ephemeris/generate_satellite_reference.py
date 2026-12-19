"""Independent reference for satellite states and geometric passes (CAT-07, 16-04).

Thresholds were predeclared in docs/satellite-qualification.md before any
comparison was made. Validation tooling only; nothing here ships in the app.

The chain shares no code with the app: CSPICE evsgp4 for the TEME state, ERFA
gmst82 for the Earth's rotation with UT1 = UTC, ERFA gd2gc for the WGS84 site,
its own east, north and up, a 1 s sweep and bisection.

  public  Published Vallado element sets and synthetic ones. Writes the
          committed fixture.
  local   The cached CelesTrak capture. Writes data/reference-cache/, which is
          never committed.

Needs the pinned wheels of scripts/ephemeris/requirements.txt and the leap
second kernel pinned in generate_topocentric_reference.py. It sends nothing over
the network.
"""
import argparse
import csv
import datetime
import hashlib
import json
import math
import platform
import sys
from pathlib import Path

import erfa
import spiceypy

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / 'data/reference-cache'
LSK = CACHE / 'naif/naif0012.tls'
LSK_SHA256 = '678e32bdb5a744117a467cd9601cd6b373f0e9bc9bbde1371d5eee39600a039b'
VECTORS = ROOT / 'test/fixtures/ephemeris/sgp4/SGP4-VER.TLE'
VECTORS_SHA256 = 'd246d1d9d768ace445a38a965713fa9ba52d80fd8a41a0502ff83d7acffe2881'
FIXTURE = ROOT / 'test/fixtures/ephemeris/satellite_pass_reference.json'
LOCAL = CACHE / 'celestrak-gp/pass-dataset.json'
CAPTURES = {
    'geodetic': (CACHE / 'celestrak-gp/geodetic-20261219T154334Z/geodetic.csv',
                 '3babb39446deaa0a886689043ec801c9904bc64fcbf816e99876c4f8964e614f'),
    'gps-ops': (CACHE / 'celestrak-gp/gps-ops-20261219T154332Z/gps-ops.csv',
                'd7a0008dc6a793f8320c393560dee17b0be9c7e5af088ce17c17a8925a4479bf'),
}

# WGS72, as the element sets are fitted: J2, J3, J4, KE, QO, SO, ER, AE.
KE = 60.0 / math.sqrt(6378.135 ** 3 / 398600.8)
GEOPHYS = [1.082616e-3, -2.53881e-6, -1.65597e-6, KE, 120.0, 78.0, 6378.135, 1.0]
UTC = datetime.timezone.utc
EPOCH_SYNTHETIC = datetime.datetime(2026, 12, 19, tzinfo=UTC)

GREENWICH = (51.4779, -0.0015, 65.8)
SYDNEY = (-33.8688, 151.2093, 22.0)
MOSCOW = (55.75, 37.62, 170.0)


def pinned(path, sha256):
    if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != sha256:
        sys.exit(f'{path.relative_to(ROOT)} is missing or differs from its pin')
    return path


def stamp(utc):
    return utc.strftime('%Y-%m-%dT%H:%M:%S.%fZ')


def elements(epoch, motion, eccentricity, inclination, node, pericenter, anomaly, bstar):
    return {'epochUtc': stamp(epoch), 'meanMotion': motion, 'eccentricity': eccentricity,
            'inclination': inclination, 'ascendingNode': node, 'argumentOfPericenter': pericenter,
            'meanAnomaly': anomaly, 'bstar': bstar}


def vallado(number):
    lines = pinned(VECTORS, VECTORS_SHA256).read_text().splitlines()
    for first, second in zip(lines, lines[1:]):
        if first.startswith(f'1 {number}') and second.startswith(f'2 {number}'):
            year = int(first[18:20])
            year += 2000 if year < 57 else 1900
            epoch = datetime.datetime(year, 1, 1, tzinfo=UTC) + datetime.timedelta(days=float(first[20:32]) - 1)
            field = first[53:61]
            bstar = float(f'{field[0].strip()}0.{field[1:6].strip()}') * 10 ** int(field[6:8])
            return elements(epoch, float(second[52:63]), float('0.' + second[26:33]), float(second[8:16]),
                            float(second[17:25]), float(second[34:42]), float(second[43:51]), bstar)
    sys.exit(f'Case {number} is not in the published file')


class Orbit:
    def __init__(self, el):
        self.el = el
        self.epoch = datetime.datetime.strptime(el['epochUtc'], '%Y-%m-%dT%H:%M:%S.%fZ').replace(tzinfo=UTC)
        self.et = spiceypy.str2et(self.epoch.strftime('%Y-%m-%dT%H:%M:%S.%f'))
        rad = math.radians
        self.elems = [0.0, 0.0, el['bstar'], rad(el['inclination']), rad(el['ascendingNode']), el['eccentricity'],
                      rad(el['argumentOfPericenter']), rad(el['meanAnomaly']),
                      el['meanMotion'] * 2 * math.pi / 1440.0, self.et]

    def state(self, utc):
        return spiceypy.evsgp4(self.et + (utc - self.epoch).total_seconds(), GEOPHYS, self.elems)


def earth_fixed(position, utc, dut1=0.0):
    midnight = utc.replace(hour=0, minute=0, second=0, microsecond=0)
    day0, day = erfa.cal2jd(utc.year, utc.month, utc.day)
    angle = erfa.gmst82(float(day0 + day), ((utc - midnight).total_seconds() + dut1) / 86400.0)
    c, s = math.cos(angle), math.sin(angle)
    return (c * position[0] + s * position[1], -s * position[0] + c * position[1], position[2])


class Site:
    def __init__(self, latitude, longitude, height):
        self.latitude, self.longitude, self.height = latitude, longitude, height
        lat, lon = math.radians(latitude), math.radians(longitude)
        self.km = [value / 1000.0 for value in erfa.gd2gc(1, lon, lat, height)]
        self.east = (-math.sin(lon), math.cos(lon), 0.0)
        self.north = (-math.sin(lat) * math.cos(lon), -math.sin(lat) * math.sin(lon), math.cos(lat))
        self.up = (math.cos(lat) * math.cos(lon), math.cos(lat) * math.sin(lon), math.sin(lat))

    def look(self, orbit, utc, dut1=0.0):
        relative = [a - b for a, b in zip(earth_fixed(orbit.state(utc)[0:3], utc, dut1), self.km)]
        dot = lambda axis: sum(a * b for a, b in zip(axis, relative))
        distance = math.sqrt(sum(a * a for a in relative))
        return (math.degrees(math.asin(max(-1.0, min(1.0, dot(self.up) / distance)))),
                math.degrees(math.atan2(dot(self.east), dot(self.north))) % 360.0,
                distance)

    def json(self):
        return {'latitude': self.latitude, 'longitude': self.longitude, 'heightMetres': self.height}


def passes(orbit, site, start, end):
    span = (end - start).total_seconds()
    at = lambda t: start + datetime.timedelta(seconds=t)
    altitude = lambda t: site.look(orbit, at(t))[0]
    times = [float(t) for t in range(int(span))] + [span]
    values = [altitude(t) for t in times]

    def crossing(a, b, above_at_a):
        while b - a > 1e-4:
            middle = (a + b) / 2
            if (altitude(middle) > 0) == above_at_a:
                a = middle
            else:
                b = middle
        return (a + b) / 2

    def highest(a, b):
        while b - a > 1e-4:
            third = (b - a) / 3
            if altitude(a + third) < altitude(b - third):
                a += third
            else:
                b -= third
        return (a + b) / 2

    found = []
    rise, first = None, 0 if values[0] > 0 else None

    def close(last, fall):
        peak = max(range(first, last + 1), key=values.__getitem__)
        low = times[max(first - 1, 0)] if rise is None else rise
        high = times[min(last + 1, len(times) - 1)] if fall is None else fall
        best = highest(max(low, times[peak] - 1), min(high, times[peak] + 1))
        look = site.look(orbit, at(best))
        found.append({
            'rise': None if rise is None else stamp(at(rise)),
            'riseAzimuth': None if rise is None else site.look(orbit, at(rise))[1],
            'peak': stamp(at(best)), 'peakAltitude': look[0], 'peakAzimuth': look[1],
            'set': None if fall is None else stamp(at(fall)),
            'setAzimuth': None if fall is None else site.look(orbit, at(fall))[1],
        })

    for i in range(1, len(times)):
        if (values[i - 1] > 0) == (values[i] > 0):
            continue
        if values[i] > 0:
            rise, first = crossing(times[i - 1], times[i], False), i
        else:
            close(i - 1, crossing(times[i - 1], times[i], True))
            rise, first = None, None
    if first is not None:
        close(len(times) - 1, None)
    return found


def separation(a, b):
    unit = lambda alt, az: (math.cos(math.radians(alt)) * math.cos(math.radians(az)),
                            math.cos(math.radians(alt)) * math.sin(math.radians(az)),
                            math.sin(math.radians(alt)))
    u, v = unit(a[0], a[1]), unit(b[0], b[1])
    cross = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
    return math.degrees(math.atan2(math.sqrt(sum(c * c for c in cross)), sum(x * y for x, y in zip(u, v))))


def case(name, el, site, start, end, sensitivity):
    orbit = Orbit(el)
    samples = []
    for i in range(9):
        utc = start + (end - start) * i / 8
        state = orbit.state(utc)
        altitude, azimuth, distance = site.look(orbit, utc)
        samples.append({'utc': stamp(utc), 'position': list(state[0:3]), 'velocity': list(state[3:6]),
                        'altitude': altitude, 'azimuth': azimuth, 'rangeKm': distance})
    found = passes(orbit, site, start, end)
    # How far the stated time and height assumptions could move a direction.
    looks = [datetime.datetime.strptime(p['peak'], '%Y-%m-%dT%H:%M:%S.%fZ').replace(tzinfo=UTC) for p in found]
    higher = Site(site.latitude, site.longitude, site.height + 10000.0)
    for utc in looks:
        base = site.look(orbit, utc)
        for key, moved in (('dut1', site.look(orbit, utc, 0.9)), ('height10km', higher.look(orbit, utc))):
            sensitivity[key] = max(sensitivity[key], separation(base, moved))
    print(f'{name}: {len(found)} passes')
    return {'name': name, 'elements': el, 'site': site.json(), 'start': stamp(start), 'end': stamp(end),
            'samples': samples, 'passes': found}


def next_hour(utc):
    return utc.replace(minute=0, second=0, microsecond=0) + datetime.timedelta(hours=1)


def day_case(name, el, coordinates, sensitivity):
    start = next_hour(Orbit(el).epoch)
    return case(name, el, Site(*coordinates), start, start + datetime.timedelta(days=1), sensitivity)


def beneath(orbit, utc):
    """Geodetic latitude and longitude, degrees, with the satellite at the zenith."""
    position = [value * 1000.0 for value in earth_fixed(orbit.state(utc)[0:3], utc)]
    longitude, latitude, _ = erfa.gc2gd(1, position)
    return math.degrees(latitude), math.degrees(longitude)


def offset_for_peak(orbit, latitude, longitude, start, end, wanted):
    """Degrees south of the track at which the pass culminates at [wanted]."""
    def peak(offset):
        site = Site(latitude - offset, longitude, 0.0)
        found = passes(orbit, site, start, end)
        return max((p['peakAltitude'] for p in found), default=-1.0)

    low, high = 0.0, 40.0
    for _ in range(30):
        middle = (low + high) / 2
        if peak(middle) > wanted:
            low = middle
        else:
            high = middle
    return low


def synthetic(node):
    return elements(EPOCH_SYNTHETIC, 15.5, 0.0005, 51.6, node, 60.0, 0.0, 1e-4)


def public_cases(sensitivity):
    near = day_case('near-earth-06251', vallado('06251'), GREENWICH, sensitivity)
    out = [near]
    # A window that opens during one pass and closes during another.
    parse = lambda s: datetime.datetime.strptime(s, '%Y-%m-%dT%H:%M:%S.%fZ').replace(tzinfo=UTC)
    out.append(case('near-earth-06251-clipped', vallado('06251'), Site(*GREENWICH),
                    parse(near['passes'][0]['peak']), parse(near['passes'][-1]['peak']), sensitivity))
    out.append(day_case('sun-synchronous-28057', vallado('28057'), SYDNEY, sensitivity))
    out.append(day_case('half-day-08195', vallado('08195'), MOSCOW, sensitivity))
    out.append(day_case('gps-28129', vallado('28129'), GREENWICH, sensitivity))

    geo = vallado('24208')
    orbit = Orbit(geo)
    start = next_hour(orbit.epoch)
    latitude, longitude = beneath(orbit, start)
    out.append(case('synchronous-24208-always-above', geo, Site(latitude, longitude, 0.0),
                    start, start + datetime.timedelta(days=1), sensitivity))
    low = vallado('28626')
    orbit = Orbit(low)
    start = next_hour(orbit.epoch)
    _, longitude = beneath(orbit, start)
    out.append(case('synchronous-28626-never', low, Site(85.0, longitude, 0.0),
                    start, start + datetime.timedelta(days=1), sensitivity))

    # Around the northernmost point of the first orbit, where the track runs east.
    middle = EPOCH_SYNTHETIC + datetime.timedelta(seconds=round(30.0 / 360.0 * 86400.0 / 15.5))
    window = (middle - datetime.timedelta(minutes=15), middle + datetime.timedelta(minutes=15))
    orbit = Orbit(synthetic(120.0))
    latitude, longitude = beneath(orbit, middle)
    out.append(case('zenith', synthetic(120.0), Site(latitude, longitude, 0.0), *window, sensitivity))
    out.append(case('north-wrap', synthetic(120.0), Site(latitude - 5.0, longitude, 0.0), *window, sensitivity))
    for name, peak in (('grazing', 0.02), ('short', 1.0), ('sliver', 0.002)):
        offset = offset_for_peak(orbit, latitude, longitude, *window, peak)
        # The sliver lasts under the app's 30 s search step; this shift puts it between two samples.
        shift = datetime.timedelta(seconds=15 if name == 'sliver' else 0)
        out.append(case(name, synthetic(120.0), Site(latitude - offset, longitude, 0.0),
                        window[0] + shift, window[1], sensitivity))
    # The same pass moved to the antimeridian, seen from each side of it.
    node = (120.0 + 180.0 - longitude) % 360.0
    latitude, _ = beneath(Orbit(synthetic(node)), middle)
    for name, side in (('longitude-east', 179.9), ('longitude-west', -179.9)):
        out.append(case(name, synthetic(node), Site(latitude - 5.0, side, 0.0), *window, sensitivity))
    return out


def local_cases(sensitivity):
    out = []
    start = datetime.datetime(2026, 12, 19, 18, tzinfo=UTC)
    for group, names in (('geodetic', ('STELLA', 'STARLETTE', 'LAGEOS 1', 'LARES')), ('gps-ops', (None,))):
        path, sha256 = CAPTURES[group]
        rows = list(csv.DictReader(pinned(path, sha256).read_text().splitlines()))
        for name in names:
            row = rows[0] if name is None else next(r for r in rows if r['OBJECT_NAME'] == name)
            epoch = datetime.datetime.strptime(row['EPOCH'], '%Y-%m-%dT%H:%M:%S.%f').replace(tzinfo=UTC)
            el = elements(epoch, float(row['MEAN_MOTION']), float(row['ECCENTRICITY']), float(row['INCLINATION']),
                          float(row['RA_OF_ASC_NODE']), float(row['ARG_OF_PERICENTER']),
                          float(row['MEAN_ANOMALY']), float(row['BSTAR']))
            for place, coordinates in (('greenwich', GREENWICH), ('sydney', SYDNEY)):
                out.append(case(f"{row['OBJECT_NAME']} {place}", el, Site(*coordinates),
                                start, start + datetime.timedelta(days=1), sensitivity))
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('mode', choices=('public', 'local'))
    mode = parser.parse_args().mode
    spiceypy.furnsh(str(pinned(LSK, LSK_SHA256)))
    sensitivity = {'dut1': 0.0, 'height10km': 0.0}
    cases = public_cases(sensitivity) if mode == 'public' else local_cases(sensitivity)
    target = FIXTURE if mode == 'public' else LOCAL
    target.write_text(json.dumps({
        'generator': 'scripts/ephemeris/generate_satellite_reference.py',
        'toolkit': spiceypy.tkvrsn('TOOLKIT'), 'erfa': erfa.__version__, 'python': platform.python_version(),
        'sensitivityDegrees': sensitivity, 'cases': cases,
    }, indent=1) + '\n')
    print(f'Wrote {target.relative_to(ROOT)}; sensitivity {sensitivity}')


if __name__ == '__main__':
    main()
