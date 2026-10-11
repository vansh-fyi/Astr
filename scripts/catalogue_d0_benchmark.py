#!/usr/bin/env python3
"""Local D0 feasibility experiment; not a production importer or cloud benchmark.

Inputs stay outside git. See docs/catalogue-d0-report.md for download commands.
Uses real OpenNGC and Gaia samples plus explicitly synthetic scale rows.
"""
import argparse
import bisect
import csv
import gzip
import hashlib
import json
import math
import platform
import random
import re
import sqlite3
import struct
import tempfile
import time
from collections import Counter
from pathlib import Path


def normalise(value):
    value = re.sub(r"\s+", "", value.upper())
    comet = re.fullmatch(r"([CPDXAI])/?(\d{4})([A-Z])(\d+)(-[A-Z0-9]+)?", value)
    if comet:
        kind, year, halfmonth, number, fragment = comet.groups()
        return f"{kind}/{year}{halfmonth}{int(number)}{fragment or ''}"
    numbered = re.fullmatch(r"(M|NGC|IC|PGC)0*(\d+)([A-Z]*)", value)
    if numbered:
        return f"{numbered[1]}{int(numbered[2])}{numbered[3]}"
    return value


def timings(call, queries):
    values = []
    for q in queries:
        start = time.perf_counter_ns()
        call(q)
        values.append((time.perf_counter_ns() - start) / 1e6)
    values.sort()
    return {"n": len(values), "p50_ms": values[len(values)//2],
            "p95_ms": values[math.ceil(len(values)*.95)-1], "max_ms": values[-1]}


def run(inputs, scale):
    rng = random.Random(20261010)
    files = [inputs / n for n in ("NGC.csv", "addendum.csv", "gaia-sample.csv", "comet.json")]
    provenance = {p.name: {"bytes": p.stat().st_size,
                          "sha256": hashlib.sha256(p.read_bytes()).hexdigest()} for p in files}
    objects, aliases = {}, set()
    for name in ("NGC.csv", "addendum.csv"):
        with (inputs / name).open() as stream:
            for row in csv.DictReader(stream, delimiter=";"):
                oid = "openngc:" + row["Name"]
                objects[oid] = row
                names = [row["Name"]]
                if row["M"]:
                    names.append("M" + row["M"])
                names += row["Identifiers"].split(",") + row["Common names"].split(",")
                aliases.update((normalise(n), oid) for n in names if n.strip())
    comet = json.loads((inputs / "comet.json").read_text())["object"]
    comet_id = "jpl:" + comet["spkid"]
    aliases.add((normalise(comet["prefix"] + "/" + comet["des"]), comet_id))
    aliases.add((normalise(comet["fullname"]), comet_id))
    with (inputs / "gaia-sample.csv").open() as stream:
        gaia = list(csv.DictReader(stream))
    assert len(gaia) == 10000, "Expected the specified bounded Gaia sample"
    assert normalise("c2025 r03") == normalise("C/2025 R3")
    assert normalise("C/2025 R3-A") != normalise("C/2025 R3-B")
    assert normalise("IC 0001") == "IC1"
    real_aliases = sorted(aliases)
    record = struct.Struct("<Qddfff")  # 36 bytes; missing optional floats are NaN
    packed = b"".join(record.pack(int(r["source_id"]), float(r["ra"]), float(r["dec"]),
                                  *(float(r[k]) if r[k] else math.nan
                                    for k in ("phot_g_mean_mag", "pmra", "pmdec")))
                       for r in sorted(gaia, key=lambda r: int(r["source_id"])))
    # Coarse equal-area longitude/sin(dec) occupancy experiment, not HEALPix.
    cells = Counter((min(63, int(float(r["ra"])/360*64)),
                     min(31, int((math.sin(math.radians(float(r["dec"])))+1)/2*32)))
                    for r in gaia)
    with tempfile.TemporaryDirectory(prefix="astr-d0-benchmark-") as scratch:
        dbpath = Path(scratch)/"aliases.db"
        db = sqlite3.connect(dbpath)
        db.execute("CREATE TABLE aliases (key TEXT, object_id TEXT, PRIMARY KEY(key,object_id)) WITHOUT ROWID")
        start = time.perf_counter()
        db.executemany("INSERT INTO aliases VALUES (?,?)", real_aliases)
        db.executemany("INSERT INTO aliases VALUES (?,?)",
                       ((f"SYNTH{i:09d}", f"synthetic:{i}") for i in range(scale)))
        db.commit()
        build_seconds = time.perf_counter()-start
        exact_sql = "SELECT object_id FROM aliases WHERE key=? LIMIT 50"
        prefix_sql = "SELECT key,object_id FROM aliases WHERE key>=? AND key<? ORDER BY key,object_id LIMIT 50"
        exact = lambda q: db.execute(exact_sql, (normalise(q),)).fetchall()
        prefix = lambda q: db.execute(prefix_sql, (q, q+'\U0010ffff')).fetchall()
        assert exact("C/2025 R3") == [(comet_id,)]
        assert exact("c2025r3") == [(comet_id,)]
        assert exact("M31") and exact("M45")
        assert not exact("ABSENT-TEST-OBJECT")
        # Explicit ambiguity fixture proves aliases may have multiple targets.
        db.executemany("INSERT INTO aliases VALUES (?,?)", [("AMBIGUOUS-FIXTURE", "synthetic:a"),
                                                            ("AMBIGUOUS-FIXTURE", "synthetic:b")])
        db.commit()
        assert len(exact("AMBIGUOUS-FIXTURE")) == 2
        exact_queries = [rng.choice(real_aliases)[0] for _ in range(1000)]
        exact_queries += [f"SYNTH{rng.randrange(scale):09d}" for _ in range(1000)]
        rng.shuffle(exact_queries)
        prefix_queries = [q[:rng.randint(2,min(len(q),7))] for q in exact_queries]
        first = timings(exact, exact_queries)
        warm = timings(exact, exact_queries)
        prefixes = timings(prefix, prefix_queries)
        miss = timings(exact, [f"MISSING{i}" for i in range(500)])
        plans = {"exact": db.execute("EXPLAIN QUERY PLAN "+exact_sql,("M31",)).fetchall(),
                 "prefix": db.execute("EXPLAIN QUERY PLAN "+prefix_sql,("NGC","NGD")).fetchall()}
        assert all("SEARCH" in row[3] for p in plans.values() for row in p), plans
        db.close()
        db_bytes = dbpath.stat().st_size
        # Sparse fence index: at most one 64 KiB block after cached manifest lookup.
        binary = Path(scratch)/"ids.bin"
        ids_per_block = 65536 // record.size
        fences = []
        base = 10**18  # intentionally above JavaScript's safe integer range
        with binary.open("wb") as stream:
            for i in range(scale):
                sid = base + i*17
                if i % ids_per_block == 0:
                    fences.append(sid)
                stream.write(record.pack(sid, rng.random()*360, rng.random()*180-90,
                                         rng.random()*22, rng.random(), rng.random()))
        reads = []
        with binary.open("rb") as stream:
            def lookup(sid):
                block = bisect.bisect_right(fences,sid)-1
                if block < 0:
                    return None
                stream.seek(block*ids_per_block*record.size)
                data = stream.read(ids_per_block*record.size)
                reads.append(len(data))
                lo, hi = 0, len(data)//record.size
                while lo < hi:
                    mid = (lo+hi)//2
                    if record.unpack_from(data,mid*record.size)[0] < sid:
                        lo = mid+1
                    else:
                        hi = mid
                if lo < len(data)//record.size:
                    row = record.unpack_from(data,lo*record.size)
                    if row[0] == sid:
                        return row
                return None
            for i in (0,ids_per_block-1,ids_per_block,scale-1):
                assert lookup(base+i*17)[0] == base+i*17
            assert lookup(base-1) is None and lookup(base+1) is None
            assert lookup(base+scale*17) is None
            queries = [base+rng.randrange(scale)*17 for _ in range(2000)]
            binary_first = timings(lookup,queries)
            binary_warm = timings(lookup,queries)
    return {"environment": {"platform": platform.platform(), "machine": platform.machine(),
                             "python": platform.python_version(), "sqlite": sqlite3.sqlite_version},
            "method": "Local sequential requests; OS cache not flushed; first pass is NOT cold storage; no cloud/network/mobile timings",
            "inputs": provenance, "comet_identity": comet,
            "openngc": {"records": len(objects), "aliases_including_comet": len(real_aliases),
                        "types": dict(Counter(r['Type'] for r in objects.values())),
                        "messier_designations": len({r['M'] for r in objects.values() if r['M']})},
            "gaia": {"sample_rows": len(gaia), "packed_bytes": len(packed),
                     "gzip_bytes": len(gzip.compress(packed,mtime=0)), "bytes_per_row": record.size,
                     "missing_pmra": sum(not r['pmra'] for r in gaia),
                     "spatial_grid": "64 RA bins x 32 sin(dec) bins; occupancy only",
                     "occupied_cells":len(cells), "max_sample_rows_per_cell":max(cells.values())},
            "sqlite": {"synthetic_rows":scale,"file_bytes":db_bytes,"build_seconds":build_seconds,
                       "exact_first_pass":first,"exact_warm":warm,"prefix":prefixes,"miss":miss,
                       "query_plans":plans},
            "binary": {"synthetic_rows":scale,"file_bytes":scale*record.size,
                       "block_rows":ids_per_block,"manifest_entries":len(fences),
                       "first_pass":binary_first,"warm":binary_warm,"max_read_bytes":max(reads),
                       "reads_per_lookup_with_cached_manifest":1},
            "checks": "Passed: designation variants, distinct fragments, M31/M45, miss, ambiguity, indexed plans, 64-bit IDs, block boundaries and absent IDs"}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inputs", type=Path, required=True)
    parser.add_argument("--scale", type=int, default=1000000)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.scale < 2000:
        parser.error("--scale must be at least 2000 for block-boundary checks")
    result = run(args.inputs,args.scale)
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(result,indent=2)+"\n")
    print(json.dumps(result,indent=2))
