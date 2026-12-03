"""Generate independent standard-altitude events with CSPICE and an extrema oracle."""

import argparse
from datetime import datetime, timedelta, timezone
from functools import lru_cache
import json
import math
from pathlib import Path
import platform
from zoneinfo import ZoneInfo

import numpy as np
import spiceypy as spice

from generate_phase11_topocentric_reference import (
    EXPECTED_TOOLKIT, FINALS, SOURCES, WGS84, finals_rows, require_pinned,
)


ARCHIVE = {
    'path': 'test/fixtures/ephemeris/phase11_event_iers_ut1.json',
    'bytes': 968,
    'sha256': 'ac404330f10f34c51725c08fdcb0b1c02728bab4ff53807375575f1e5ee0f8dc',
}
TARGETS = (10, 301, 199, 299, 4, 5, 6, 7, 8, 9)
FIXED_DIRECTION = {'raDegrees': 101.287155, 'decDegrees': -16.716116}
LIMITS = {
    'likeForLikeSeconds': 5.0,
    'narrowLikeForLikeSeconds': 25.0,
    'utcPolicySeconds': 30.0,
    'utcPolicyResidualAllowanceDegrees': 25 / 3600,
    'utcPolicyResidualRateAllowanceDegreesPerSecond': 0.00002,
    'referenceRefinementSeconds': 0.025,
    'referenceConvergenceSeconds': 0.05,
}
CONTACT_REFRACTION = 34 / 60


def parse_local(value, zone):
    return datetime.fromisoformat(value).replace(tzinfo=ZoneInfo(zone))


def spec(label, zone, latitude, longitude, height, local_start, targets, kind='civilDay'):
    start = parse_local(local_start, zone)
    end = start + (timedelta(hours=1) if kind == 'tracer' else timedelta(days=1))
    return {
        'name': label, 'zone': zone, 'latitude': latitude, 'longitude': longitude,
        'heightMetres': height, 'startLocal': start.isoformat(), 'endLocal': end.isoformat(),
        'windowClass': kind, 'targets': targets,
    }


TRACER = spec('Arctic narrow midday Sun', 'UTC', 67.392, 0.82, 0,
              '2024-12-21T11:30:00', (10,), 'tracer')
MATRIX = (
    spec('Quito near rotation coverage start', 'America/Guayaquil', -0.1807, -78.4678, 2850,
         '2000-01-02', (10, 301, None)),
    spec('London DST start', 'Europe/London', 51.4779, -0.0015, 46, '2025-03-30', TARGETS),
    spec('London DST end', 'Europe/London', 51.4779, -0.0015, 46, '2025-10-26', (10, 301, None)),
    spec('London local-noon night frame', 'Europe/London', 51.4779, -0.0015, 46,
         '2025-10-25T12:00:00', (10, 301), 'localNoon'),
    spec('Fiji antimeridian', 'Pacific/Fiji', -16.5, 180, 20, '2026-07-15', TARGETS),
    spec('Tromsø polar day', 'Europe/Oslo', 69.6492, 18.9553, 100, '2025-06-21', (10, 301, 5, None)),
    spec('Tromsø polar night', 'Europe/Oslo', 69.6492, 18.9553, 100, '2024-12-21', (10, 301, 5, None)),
    spec('Arctic grazing civil day', 'UTC', 67.392, 0.82, 0, '2024-12-21', (10,), 'grazingDay'),
    spec('Mauna Kea high site', 'Pacific/Honolulu', 19.8207, -155.4681, 4205,
         '2026-07-15', (10, 301, 299, None)),
    spec('Upper height-bound test site', 'Asia/Kathmandu', 28.0, 86.9, 10000,
         '2026-07-15', (10, 301)),
    spec('Tokyo Moon set only', 'Asia/Tokyo', 35.6762, 139.6503, 42, '2026-07-10', (301,)),
    spec('Tokyo Moon rise only', 'Asia/Tokyo', 35.6762, 139.6503, 42, '2026-07-24', (301,)),
    spec('Tromsø first winter light', 'Europe/Oslo', 69.6492, 18.9553, 100,
         '2026-01-16', (10, 301), 'grazingDay'),
    spec('Sydney predicted orientation', 'Australia/Sydney', -33.8568, 151.2153, 58,
         '2027-02-25', (10, 301, 299, None)),
)


def altitude_residual(latitude, longitude, height, target):
    lon, lat = math.radians(longitude), math.radians(latitude)
    site = spice.georec(lon, lat, height / 1000, WGS84['equatorialRadiusKm'], WGS84['flattening'])
    up = np.array([math.cos(lat) * math.cos(lon), math.cos(lat) * math.sin(lon), math.sin(lat)])

    @lru_cache(maxsize=16000)
    def at(et):
        if target is None:
            direction = spice.radrec(1, math.radians(FIXED_DIRECTION['raDegrees']),
                                     math.radians(FIXED_DIRECTION['decDegrees']))
            site_state = spice.sxform('ITRF93', 'J2000', et) @ np.r_[site, 0, 0, 0]
            velocity = spice.spkssb(399, et, 'J2000')[3:] + site_state[3:]
            local = spice.pxform('J2000', 'ITRF93', et) @ spice.stelab(direction, velocity)
            return math.degrees(math.asin(float(up @ local) / np.linalg.norm(local))) + CONTACT_REFRACTION

        state, _ = spice.azlcpo('ELLIPSOID', str(target), et, 'CN+S', False, True,
                                site, 'EARTH', 'ITRF93')
        semidiameter = {10: 16 / 60, 301: None}.get(target, 0.0)
        if semidiameter is None:
            semidiameter = math.degrees(math.asin(1737.4 / state[0]))
        return math.degrees(state[2]) + CONTACT_REFRACTION + semidiameter

    return at


def solve(func, left, right):
    fl, fr = func(left), func(right)
    if fl == 0:
        return left
    if fr == 0:
        return right
    if (fl < 0) == (fr < 0):
        raise ValueError('Root must be bracketed')
    while right - left > LIMITS['referenceRefinementSeconds']:
        # Interpolate away from flat endpoints, with a guaranteed contraction.
        fraction = min(0.9, max(0.1, -fl / (fr - fl)))
        t = left + fraction * (right - left)
        f = func(t)
        if (f < 0) == (fl < 0):
            left, fl = t, f
        else:
            right, fr = t, f
    return (left + right) / 2


def reference(at, start, end, step):
    # Search the derivative independently of the residual's endpoint signs.
    def rate(t):
        return (at(t + 1) - at(t - 1)) / 2

    grid = [start + i * step for i in range(math.ceil((end - start) / step))] + [end]
    slopes = [rate(t) for t in grid]
    extrema = [
        solve(rate, grid[i], grid[i + 1])
        for i, (left, right) in enumerate(zip(slopes, slopes[1:]))
        if (left < 0) != (right < 0)
    ]
    boundaries = [start, *extrema, end]
    events = [
        ('rise' if at(a) < 0 else 'set', solve(at, a, b))
        for a, b in zip(boundaries, boundaries[1:])
        if at(a) * at(b) < 0
    ]
    near_horizon_curvature = [
        abs(right - left) / (grid[i + 1] - grid[i])
        for i, (left, right) in enumerate(zip(slopes, slopes[1:]))
        if max(abs(at(grid[i])), abs(at(grid[i + 1]))) <= 15
    ]
    return events, {
        'maxSampledRateDegreesPerSecond': max(map(abs, slopes)),
        'maxSampledNearHorizonCurvatureDegreesPerSecondSquared': max(near_horizon_curvature, default=0),
    }


def utc(et):
    return spice.et2utc(et, 'ISOC', 6) + 'Z'


def check_archive(repository, path):
    arc = repository / ARCHIVE['path']
    require_pinned(ARCHIVE, arc)
    rows = json.loads(arc.read_text(encoding='ascii'))
    if path:
        require_pinned(FINALS, path)
        if finals_rows(path, {row[0] for row in rows}) != rows:
            raise SystemExit('IERS archive rows differ from the pinned full publication')
    return {mjd: dict(quality=flag, ut1MinusUtcSeconds=dut1, formalUncertaintySeconds=sigma)
            for mjd, flag, dut1, sigma in rows}


def needed_mjds(windows):
    mjds = set()
    for window in windows:
        a, b = (datetime.fromisoformat(window[key]).timestamp() for key in ('startLocal', 'endLocal'))
        mjds.update(range(math.floor(a / 86400) + 40587, math.floor(b / 86400) + 40589))
    return mjds


def window_results(window, samples):
    start, end = (
        spice.str2et(datetime.fromisoformat(window[key]).astimezone(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'))
        for key in ('startLocal', 'endLocal')
    )
    mjds = sorted(needed_mjds([window]))
    rows = [dict(mjd=mjd, **samples[mjd]) for mjd in mjds]
    measured = all(row['quality'] == 'I' for row in rows) and utc(end) <= SOURCES['eop']['measuredThroughUtc']
    for target in window['targets']:
        at = altitude_residual(window['latitude'], window['longitude'], window['heightMetres'], target)
        coarse, _ = reference(at, start, end, 120)
        fine, sampled_bounds = reference(at, start, end, 60)
        if len(coarse) != len(fine) or any(
                a[0] != b[0] or abs(a[1] - b[1]) > LIMITS['referenceConvergenceSeconds']
                for a, b in zip(coarse, fine)):
            raise SystemExit(f"Independent reference did not converge: {window['name']}, {target}")
        result = {key: value for key, value in window.items() if key != 'targets'}
        result.update({
            'target': target, 'fixedDirection': FIXED_DIRECTION if target is None else None,
            'startUtc': utc(start), 'endUtc': utc(end),
            'orientation': 'measured' if measured else 'predicted',
            'ut1Rows': rows,
            'sampledBounds': sampled_bounds,
            'outcome': 'events' if fine else ('alwaysAbove' if at(start) > 0 else 'alwaysBelow'),
            'crossings': [
                {'kind': kind, 'utc': utc(t), 'slopeDegreesPerSecond': (at(t + 1) - at(t - 1)) / 2}
                for kind, t in fine
            ],
        })
        if window['windowClass'] == 'tracer':
            bins = [start + i * 600 for i in range(7)]
            former_changes = sum((at(a) < 0) != (at(b) < 0) for a, b in zip(bins, bins[1:]))
            if former_changes != 0 or len(fine) != 2 or (fine[0][1] - start) // 600 != (fine[1][1] - start) // 600:
                raise SystemExit('Tracer must contain exactly two crossings inside one former 600 s bin')
            result['formerEndpointSignChanges'] = former_changes
        yield result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in SOURCES:
        parser.add_argument(key, type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--verify-finals', type=Path)
    parser.add_argument('--tracer-only', action='store_true')
    args = parser.parse_args()
    if (spice.__version__, spice.tkvrsn('TOOLKIT')) != EXPECTED_TOOLKIT:
        raise SystemExit('Unexpected reference toolkit')
    for key, source in SOURCES.items():
        require_pinned(source, getattr(args, key))
    repository = Path(__file__).resolve().parents[2]
    samples = check_archive(repository, args.verify_finals)
    for key in SOURCES:
        spice.furnsh(str(getattr(args, key)))
    windows = [TRACER] if args.tracer_only else [TRACER, *MATRIX]
    fixture = {
        'schemaVersion': 1,
        'sources': {**SOURCES, 'iersFinals': FINALS, 'iersSamples': ARCHIVE},
        'reference': {
            'toolkit': EXPECTED_TOOLKIT[1], 'spiceypy': EXPECTED_TOOLKIT[0],
            'python': platform.python_version(), 'numpy': np.__version__,
            'model': 'CSPICE azlcpo CN+S ITRF93, or stelab and ITRF93 for fixed GCRS direction',
            'loadOrder': list(SOURCES),
            'search': 'Central derivative extrema at 120 s and 60 s, then independent guarded secant roots',
            'units': {'angles': 'degrees', 'distance': 'kilometres', 'time': 'seconds'},
            'membership': '[startUtc, endUtc)',
        },
        'ellipsoid': WGS84,
        'limits': LIMITS,
        'windows': [result for window in windows for result in window_results(window, samples)],
    }
    args.output.write_text(json.dumps(fixture, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
