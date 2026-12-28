#!/usr/bin/env python3
"""Check the bounded UTC-as-UT1 policy behind JplOperationCoverage.rotationEndUtc.

Phase 19 plan 09 (owner decision EPH-MECHANISM = bounded-utc-policy).

Between the end of the measured Phase 11 comparison and the proposed end, the
app uses UTC as UT1. The error of that choice is the hour-angle error of the
unknown UT1 - UTC, bounded by the rule that keeps |UT1 - UTC| below 0.9 s until
continuous UTC takes effect (BIPM CGPM 28th meeting, Resolution 5 (2026)).
This script does not measure the error against a kernel. It checks, from the
published USNO finals2000A series, that:

  1. the file is the revision the ledger names (byte count and SHA-256),
  2. every row from the first row up to the proposed end carries a UT1 - UTC
     value and the largest magnitude is below the 0.9 s limit,
  3. 0.9 s times the sidereal rate (15.0410686 arcsec/s) plus the height budget
     is inside the limits declared before comparison in
     docs/data/astronomy-phase-11-qualification.json.

Only the Python standard library is used. Nothing is fetched. Pass the path of a
copy you retrieved and verified yourself:

    python3 scripts/ephemeris/check_ut1_utc_bound.py /path/to/finals2000A.all

Exit status is 0 only when every check passes. The script prints one JSON
object with the numbers recorded in docs/data/astronomy-phase-19-extension.json.
"""

import argparse
import datetime as dt
import hashlib
import json
import math
import pathlib
import sys

# The revision the Phase 19 ledger records (USNO, Last-Modified 2026-12-24).
RECORDED_SHA256 = '71d2f74e5e987a245b6bf3af9444b7fc21d158c7f44d20127d3ab4f8a7d8af5d'
RECORDED_BYTES = 3785756
# 0.9 s is the UTC rule; 2027-05-20 is when continuous UTC becomes effective.
POLICY_LIMIT_SECONDS = 0.9
PROPOSED_END = dt.date(2027, 5, 20)
# Mean sidereal rate of the Earth, arcseconds of hour angle per second of time.
SIDEREAL_ARCSEC_PER_SECOND = 15.0410686
MJD_EPOCH = dt.date(1858, 11, 17)
LEDGER = pathlib.Path(__file__).resolve().parents[2] / 'docs' / 'data' / 'astronomy-phase-11-qualification.json'


def parse_rows(text):
    """Yield (date, flag, ut1_utc_seconds or None) for each finals2000A row."""
    for line in text.splitlines():
        if len(line) < 68:
            continue
        mjd = int(float(line[7:15]))
        date = MJD_EPOCH + dt.timedelta(days=mjd)
        flag = line[57]
        value = line[58:68].strip()
        yield date, flag, (float(value) if value else None)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('finals', help='path to a copy of finals2000A.all')
    parser.add_argument('--sha256', default=RECORDED_SHA256, help='expected SHA-256 of the file')
    parser.add_argument('--bytes', type=int, default=RECORDED_BYTES, help='expected byte count')
    parser.add_argument('--end', default=PROPOSED_END.isoformat(), help='proposed exclusive end (UTC date)')
    args = parser.parse_args()

    data = pathlib.Path(args.finals).read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    failures = []
    if len(data) != args.bytes:
        failures.append(f'byte count {len(data)} differs from {args.bytes}')
    if digest != args.sha256:
        failures.append(f'SHA-256 {digest} differs from {args.sha256}')

    end = dt.date.fromisoformat(args.end)
    rows = list(parse_rows(data.decode('ascii')))
    in_range = [row for row in rows if row[0] < end]
    missing = [row[0].isoformat() for row in in_range if row[2] is None]
    if missing:
        failures.append(f'{len(missing)} rows before {end} have no UT1 - UTC (first {missing[0]})')
    if not any(row[0] == end - dt.timedelta(days=1) for row in in_range):
        failures.append(f'no row for {end - dt.timedelta(days=1)}')

    values = [(abs(v), d, f) for d, f, v in in_range if v is not None]
    largest = max(values)
    window_start = dt.date(2027, 2, 27)
    window = [(abs(v), d, f) for d, f, v in in_range if v is not None and d >= window_start]
    window_largest = max(window)
    last_measured = max(d for d, f, v in in_range if f == 'I' and v is not None)
    if largest[0] >= POLICY_LIMIT_SECONDS:
        failures.append(f'largest |UT1 - UTC| {largest[0]} s on {largest[1]} is not below {POLICY_LIMIT_SECONDS} s')

    ledger = json.loads(LEDGER.read_text())
    limits = ledger['operation']['limits']
    height_metres = ledger['height']['qualificationGroundMaxMetres']
    height_arcsec = math.degrees(math.asin(height_metres / 1000 / ledger['height']['minimumConservativeTargetRangeKm'])) * 3600
    bound_arcsec = POLICY_LIMIT_SECONDS * SIDEREAL_ARCSEC_PER_SECOND
    combined_arcsec = bound_arcsec + height_arcsec
    if bound_arcsec > limits['utcVerifiedHeightArcsec']:
        failures.append(f'bound {bound_arcsec:.2f} arcsec exceeds the verified-height limit {limits["utcVerifiedHeightArcsec"]}')
    if combined_arcsec > limits['utcFallbackArcsec']:
        failures.append(f'bound with height budget {combined_arcsec:.2f} arcsec exceeds {limits["utcFallbackArcsec"]}')
    if combined_arcsec > limits['productDisplayArcsec']:
        failures.append(f'bound with height budget {combined_arcsec:.2f} arcsec exceeds {limits["productDisplayArcsec"]}')

    result = {
        'finalsBytes': len(data),
        'finalsSha256': digest,
        'proposedEndExclusiveUtc': f'{end.isoformat()}T00:00:00Z',
        'rowsChecked': len(in_range),
        'lastMeasuredDate': last_measured.isoformat(),
        'largestAbsUt1MinusUtcSeconds': largest[0],
        'largestAbsUt1MinusUtcDate': largest[1].isoformat(),
        'largestAbsUt1MinusUtcFlag': largest[2],
        'windowStartUtc': f'{window_start.isoformat()}T00:00:00Z',
        'windowLargestAbsUt1MinusUtcSeconds': window_largest[0],
        'windowLargestAbsUt1MinusUtcDate': window_largest[1].isoformat(),
        'policyLimitSeconds': POLICY_LIMIT_SECONDS,
        'siderealArcsecPerSecond': SIDEREAL_ARCSEC_PER_SECOND,
        'hourAngleBoundArcsec': round(bound_arcsec, 2),
        'heightBudgetArcsec': round(height_arcsec, 2),
        'boundWithHeightBudgetArcsec': round(combined_arcsec, 2),
        'limitsArcsec': {
            'utcVerifiedHeight': limits['utcVerifiedHeightArcsec'],
            'utcFallback': limits['utcFallbackArcsec'],
            'productDisplay': limits['productDisplayArcsec'],
        },
        'passed': not failures,
        'failures': failures,
    }
    print(json.dumps(result, indent=2))
    return 0 if not failures else 1


if __name__ == '__main__':
    sys.exit(main())
