"""Generate geometric reader fixtures with CSPICE, never with the Dart reader.

Run in a temporary environment with spiceypy==8.2.0. No network calls.
The kernel is downloaded separately from NAIF; no runtime app dependency.
"""
import argparse
import hashlib
import json
from pathlib import Path
import platform
import random

import spiceypy as spice


def generate(kernel: Path) -> dict:
    digest = hashlib.sha256(kernel.read_bytes()).hexdigest()
    if digest != '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c':
        raise ValueError('Kernel differs from the pinned DE442s investigation artifact')
    if spice.__version__ != '8.2.0':
        raise ValueError('Use the pinned SpiceyPy 8.2.0 reference environment')
    spice.kclear()
    spice.furnsh(str(kernel))
    objects = list(map(int, spice.spkobj(str(kernel))))
    coverage = {str(target): list(spice.spkcov(str(kernel), target)) for target in objects}
    low = max(row[0] for row in coverage.values())
    high = min(row[-1] for row in coverage.values())
    # Numerical reader parity thresholds, fixed before evaluating our reader.
    # These are not angular/event accuracy claims about the physical sky.
    limits = {"positionKm": 1e-5, "velocityKmPerSecond": 1e-10}
    epochs = [low, low + 0.001, -1.0, 0.0, 1.0, 844128000.0, high - 0.001, high]
    # Pin real segment record boundaries, with both adjacent sides represented.
    handle = spice.dafopr(str(kernel))
    segments = []
    try:
        spice.dafbfs(handle)
        while spice.daffna():
            dc, ic = spice.dafus(spice.dafgs(), 2, 6)
            target, centre, frame, kind, first, last = map(int, ic)
            initial, interval, size, records = map(float, spice.dafgda(handle, last - 3, last))
            if kind != 2 or frame != 1:
                raise ValueError("Prototype only supports J2000 type 2")
            boundary = initial + int(records // 2) * interval
            epochs.extend([boundary - 0.001, boundary, boundary + 0.001])
            segments.append({"target": target, "centre": centre, "frame": frame, "type": kind,
                             "startTdbSeconds": float(dc[0]), "endTdbSeconds": float(dc[1]),
                             "recordSeconds": interval})
    finally:
        spice.dafcls(handle)
    rng = random.Random(442)
    epochs.extend(rng.uniform(low, high) for _ in range(16))
    epochs = sorted(et for et in set(epochs) if low <= et <= high)
    pairs = [(target, 0) for target in objects] + [(301, 399), (10, 399), (199, 399),
                                                 (299, 399), (399, 301), (5, 399)]
    vectors = []
    for target, observer in pairs:
        for et in epochs:
            state, _ = spice.spkez(target, et, 'J2000', 'NONE', observer)
            vectors.append({"target": target, "observer": observer, "tdbSeconds": et,
                            "state": list(map(float, state))})
    result = {
        "purpose": "Independent implementation parity on the same kernel; not physical sky accuracy",
        "kernel": {"name": "de442s.bsp", "source": "https://naif.jpl.nasa.gov/pub/naif/generic_kernels/spk/planets/de442s.bsp",
                   "sha256": hashlib.sha256(kernel.read_bytes()).hexdigest(), "bytes": kernel.stat().st_size},
        "reference": {"spiceypy": spice.__version__, "toolkit": spice.tkvrsn('TOOLKIT'),
                      "host": platform.platform(), "frame": "J2000", "aberration": "NONE",
                      "time": "TDB seconds from J2000", "positionUnit": "km", "velocityUnit": "km/s"},
        "readerTolerance": limits, "segments": segments, "vectors": vectors,
        "unsupportedBodyCentres": [499, 599, 699, 799, 899, 999],
    }
    spice.kclear()
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('kernel', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    data = generate(args.kernel)
    args.output.write_text(json.dumps(data, indent=2) + '\n')
    print(json.dumps({"kernel": data['kernel'], "segments": len(data['segments']),
                      "vectors": len(data['vectors'])}, indent=2))
