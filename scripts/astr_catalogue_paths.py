#!/usr/bin/env python3
"""Prototype of the three catalogue lookup paths (D0/D1 logic; not production code).

Path 1  local index: bundled or downloaded SQLite, exact designation first, then prefix.
Path 2  static blocks: sorted fixed-size blocks behind a two-level fence index, read by
        HTTP range requests from plain static storage. No Worker, no database.
Path 3  live upstream: the device asks CDS, JPL or CelesTrak directly.

Inputs stay outside git (see docs/catalogue-d0-report.md for the downloads).
Reads no secrets, sends no user data, and makes only small read-only requests.
Run with --help. The shared test vectors are docs/data/catalogue-paths-vectors.json;
scripts/astr_catalogue_paths.dart passes the same vectors.
"""
import argparse
import bisect
import http.client
import http.server
import json
import math
import platform
import random
import re
import socketserver
import sqlite3
import struct
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

RECORD = struct.Struct("<Qddfff")  # 36 bytes: id, ra, dec, mag, pmra, pmdec
BLOCK_BYTES = 65520  # 1,820 records, an exact multiple of the record size
BLOCK_ROWS = BLOCK_BYTES // RECORD.size
PAGE_FENCES = 512  # 4,096 bytes of 64-bit first ids per second-level page
USER_AGENT = "Astr-D0-prototype/0.1 (research prototype; set a contact before production use)"


# ----------------------------------------------------------------------------- identity

_ASCII_SPACE = " \t\n\r\f\v"
_NAME_CHARS = "A-Z0-9'\u02bb-"  # an interstellar name may start with the letter-like U+02BB
# Proposed bounds, not measured: the catalogues' published extents, used only to hide a namespace
# a bare number cannot belong to. A bound never decides that an object exists.
NUMBER_BOUNDS = {"messier": (1, 110), "ngc": (1, 7840), "ic": (1, 5386), "pgc": (1, 999_999_999),
                 "hip": (1, 120_404), "norad": (1, 999_999_999), "satcat": (1, 999_999_999)}
GAIA_DR3_DIGITS = (10, 19)  # the smallest DR3 source id has ten digits
GAIA_MAX = 2 ** 63 - 1
CHOICE_ORDER = ("messier", "ngc", "ic", "pgc", "hip", "gaia_dr3", "norad", "satcat")
_PREFIX_NAMESPACE = {"M": "messier", "NGC": "ngc", "IC": "ic", "PGC": "pgc", "HIP": "hip"}


def _ascii_upper(text):
    return re.sub("[a-z]", lambda m: m[0].upper(), text)


def _ascii_lower(text):
    return re.sub("[A-Z]", lambda m: m[0].lower(), text)


def _strip_space(text):
    return "".join(c for c in text if c not in _ASCII_SPACE)


def normalise(value):
    """Designation grammar: ASCII case and spacing fold, comet fragments stay distinct.

    Only ASCII letters and whitespace fold, as in the `alias-1` normaliser; every other code
    point is kept, so no Unicode folding is claimed.
    """
    spaced = re.fullmatch(r"[ \t\n\r\f\v]*([0-9]+)[ \t\n\r\f\v]*[Ii](?:[ \t\n\r\f\v]*/[ \t\n\r\f\v]*|[ \t\n\r\f\v]+)([A-Za-z\u02bb].*?)[ \t\n\r\f\v]*", value)
    if spaced:  # "3I ATLAS" is the interstellar designation "3I/ATLAS"
        value = f"{int(spaced[1])}I/{spaced[2]}"
    value = _ascii_upper(_strip_space(value))
    comet = re.fullmatch(r"([CPDXAI])/?([0-9]{4})([A-Z])([0-9]+)(-[A-Z0-9]+)?", value)
    if comet:
        kind, year, halfmonth, number, fragment = comet.groups()
        return f"{kind}/{year}{halfmonth}{int(number)}{fragment or ''}"
    numbered = re.fullmatch(r"(M|NGC|IC|PGC|HIP|GAIADR3|NORAD|SATCAT)0*([0-9]+)([A-Z]*)", value)
    if numbered:
        return f"{numbered[1]}{int(numbered[2])}{numbered[3]}"
    interstellar = re.fullmatch(r"0*([0-9]+)I/(.+)", value)
    if interstellar:
        return f"{int(interstellar[1])}I/{interstellar[2]}"
    return value


_SMALL_BODY = (r"(?:[CPDXAI]/[0-9]{4}[A-Z][0-9]+(?:-[A-Z0-9]+)?"
               r"|[0-9]+[PD](?:-[A-Z0-9]+)?(?:/[" + _NAME_CHARS + r"]+)?"
               r"|[0-9]+I(?:/[A-Z\u02bb][" + _NAME_CHARS + r"]*)?"
               r"|[0-9]{4}[A-Z]{2}[0-9]*|(?:ASTEROID|MPC)[0-9]+|\([0-9]+\)(?:[A-Z][A-Z0-9-]*)?)")


def route_query(value, legacy_slugs=()):
    """Classify explicit namespaces; never infer a namespace from a bare number."""
    return classify_query(value, legacy_slugs)["route"]


def _bare_number_choices(digits):
    number = int(digits)
    out = []
    for wire in CHOICE_ORDER:
        if wire == "gaia_dr3":
            width = len(str(number))
            if GAIA_DR3_DIGITS[0] <= width <= GAIA_DR3_DIGITS[1] and number <= GAIA_MAX:
                out.append(wire)
        else:
            low, high = NUMBER_BOUNDS[wire]
            if low <= number <= high:
                out.append(wire)
    return out


def _small_body_designation(key):
    comet = re.fullmatch(r"([CPDXAI])/([0-9]{4})([A-Z])([0-9]+)(-[A-Z0-9]+)?", key)
    if comet:
        return f"{comet[1]}/{comet[2]} {comet[3]}{comet[4]}{comet[5] or ''}"
    provisional = re.fullmatch(r"([0-9]{4})([A-Z]{2})([0-9]*)", key)
    if provisional:
        return f"{provisional[1]} {provisional[2]}{provisional[3]}"
    numbered = re.fullmatch(r"(?:ASTEROID|MPC)([0-9]+)|\(([0-9]+)\).*", key)
    if numbered:
        return str(int(numbered[1] or numbered[2]))
    periodic = re.fullmatch(r"([0-9]+[PD])(-[A-Z0-9]+)?(?:/.*)?", key)
    if periodic:
        return f"{periodic[1]}{periodic[2] or ''}"
    return key  # an interstellar designation such as 3I/ATLAS is already in provider form


def classify_query(value, legacy_slugs=()):
    """The shared search grammar: route, namespace, keys and the validated provider designation.

    `designation` is set only for a fully validated explicit designation; it is what an adapter may
    send. A bare number, a name and any out-of-range number leave it empty, so no request follows.
    `key` is the searchable form, `alias_key` the key the namespace's alias index stores.
    """
    text = value.strip(_ASCII_SPACE)
    key = normalise(value)
    out = {"route": "name_candidates", "namespace": None, "key": key, "alias_key": key,
           "designation": None, "valid": True, "reason": None, "choices": []}
    if not key:
        out.update(route="empty", alias_key="")
        return out
    if re.fullmatch(r"[0-7][0-9A-HJKMNP-TV-Z]{12}", text) and re.search("[A-Z]", text):
        out.update(route="canonical_id", key=text, alias_key=text, designation=text)
        return out
    if text in legacy_slugs:
        out.update(route="legacy_route", key=text, alias_key=text, designation=text)
        return out
    explicit = re.fullmatch(r"(GAIADR3|NORAD|SATCAT)([0-9]+)", key)
    if explicit:
        digits = explicit[2].lstrip("0") or "0"
        wire = {"GAIADR3": "gaia_dr3", "NORAD": "norad", "SATCAT": "satcat"}[explicit[1]]
        if wire == "gaia_dr3":
            ok = GAIA_DR3_DIGITS[0] <= len(digits) <= GAIA_DR3_DIGITS[1] and int(digits) <= GAIA_MAX
        else:
            ok = NUMBER_BOUNDS[wire][0] <= int(digits) <= NUMBER_BOUNDS[wire][1]
        out.update(route="gaia_dr3" if wire == "gaia_dr3" else "satcat", namespace=wire, alias_key=digits,
                   designation=digits if ok else None, valid=ok, reason=None if ok else "out_of_range")
        return out
    if re.fullmatch(_SMALL_BODY, key):
        out.update(route="small_body", namespace="sbdb", designation=_small_body_designation(key))
        return out
    fixed = re.fullmatch(r"(M|NGC|IC|PGC|HIP)([0-9]+)([A-Z]*)", key)
    if fixed:
        wire = _PREFIX_NAMESPACE[fixed[1]]
        low, high = NUMBER_BOUNDS[wire]
        ok = low <= int(fixed[2]) <= high
        shown = f"M{fixed[2]}{fixed[3]}" if fixed[1] == "M" else f"{fixed[1]} {fixed[2]}{fixed[3]}"
        out.update(route="fixed_catalogue", namespace=wire, alias_key=fixed[2] if wire == "hip" else key,
                   designation=shown if ok else None, valid=ok, reason=None if ok else "out_of_range")
        return out
    if re.fullmatch(r"[0-9]+", key):
        choices = _bare_number_choices(key)
        out.update(route="choose_namespace", alias_key=str(int(key)), choices=choices,
                   valid=bool(choices), reason=None if choices else "out_of_range")
        return out
    out.update(namespace="name", alias_key=_ascii_lower(" ".join(re.split("[ \t\n\r\f\v]+", value.strip(_ASCII_SPACE)))))
    return out


def availability(online, pending, covered, truncated, local_hits):
    """Completeness is independent of connectivity and HTTP success."""
    if pending:
        return "pending"
    if covered and not truncated:
        return "complete"
    return "partial" if local_hits else "unavailable"


# ----------------------------------------------------------------------------- path 1

def local_search(db, query, limit=50):
    """Exact designation matches first, then prefix matches, deduplicated, at most `limit`."""
    key = normalise(query)
    rows = db.execute("SELECT object_id FROM aliases WHERE key=? LIMIT ?", (key, limit)).fetchall()
    found = [r[0] for r in rows]
    if len(found) < limit:
        prefix = db.execute(
            "SELECT object_id FROM aliases WHERE key>=? AND key<? AND key<>? ORDER BY key,object_id LIMIT ?",
            (key, key + "\U0010ffff", key, limit)).fetchall()
        for (oid,) in prefix:
            if oid not in found:
                found.append(oid)
    return found[:limit]


# ----------------------------------------------------------------------------- path 2

def build_blocks(ids):
    """Returns (data, page_bytes_list, root). `ids` must be sorted and unique."""
    data = bytearray()
    fences = []
    for i, sid in enumerate(ids):
        if i % BLOCK_ROWS == 0:
            fences.append(sid)
        data += RECORD.pack(sid, (i * 7) % 360, (i * 3) % 180 - 90, 10 + (i % 12), 0.0, 0.0)
    pages = [fences[i:i + PAGE_FENCES] for i in range(0, len(fences), PAGE_FENCES)]
    page_bytes = [struct.pack(f"<{len(p)}Q", *p) for p in pages]
    root = [p[0] for p in pages]
    return bytes(data), page_bytes, root


class StaticStore:
    """Counts reads and bytes. `fetch(name, offset, length)` is the only way data is read."""

    def __init__(self, fetch):
        self.fetch, self.reads, self.bytes = fetch, 0, 0

    def read(self, name, offset, length):
        data = self.fetch(name, offset, length)
        self.reads += 1
        self.bytes += len(data)
        return data


def lookup_id(store, root, total_rows, sid):
    """Root (cached in memory) -> one second-level page -> one data block. Two reads per miss."""
    page = bisect.bisect_right(root, sid) - 1
    if page < 0:
        return None
    blocks = math.ceil(total_rows / BLOCK_ROWS)
    first_block = page * PAGE_FENCES
    count = min(PAGE_FENCES, blocks - first_block)
    raw = store.read("pages.bin", page * PAGE_FENCES * 8, count * 8)
    if len(raw) != count * 8:
        raise ValueError("Incomplete index page")
    fences = struct.unpack(f"<{count}Q", raw)
    block = first_block + bisect.bisect_right(fences, sid) - 1
    expected = min(BLOCK_ROWS, total_rows - block * BLOCK_ROWS) * RECORD.size
    data = store.read("data.bin", block * BLOCK_BYTES, expected)
    if len(data) != expected:
        raise ValueError("Incomplete data block")
    lo, hi = 0, len(data) // RECORD.size
    while lo < hi:
        mid = (lo + hi) // 2
        if RECORD.unpack_from(data, mid * RECORD.size)[0] < sid:
            lo = mid + 1
        else:
            hi = mid
    if lo < len(data) // RECORD.size:
        row = RECORD.unpack_from(data, lo * RECORD.size)
        if row[0] == sid:
            return row
    return None


def manifest_size(rows):
    """Bytes of index needed to find any row: (root, all pages)."""
    blocks = math.ceil(rows / BLOCK_ROWS)
    pages = math.ceil(blocks / PAGE_FENCES)
    return {"rows": rows, "blocks": blocks, "pages": pages, "root_bytes": pages * 8, "page_bytes": blocks * 8}


class RangeHandler(http.server.BaseHTTPRequestHandler):
    """Static file server with single-range support, to exercise real HTTP range reads."""
    directory = None
    delay = 0.0

    def log_message(self, *args):
        pass

    def do_GET(self):
        path = Path(self.directory) / self.path.lstrip("/")
        size = path.stat().st_size
        match = re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
        start, end = (int(match[1]), int(match[2] or size - 1)) if match else (0, size - 1)
        end = min(end, size - 1)
        with path.open("rb") as stream:
            stream.seek(start)
            body = stream.read(end - start + 1)
        time.sleep(self.delay)
        self.send_response(206 if match else 200)
        self.send_header("Content-Length", str(len(body)))
        if match:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.end_headers()
        self.wfile.write(body)


def serve(directory, delay=0.0):
    handler = type("Handler", (RangeHandler,), {"directory": directory, "delay": delay})
    server = socketserver.ThreadingTCPServer(("127.0.0.1", 0), handler)
    server.daemon_threads = True
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


def validate_range(status, headers, body, offset, length, total):
    expected = f"bytes {offset}-{offset + length - 1}/{total}"
    if status != 206 or headers.get("Content-Range") != expected:
        raise ValueError("Unexpected HTTP range response")
    if headers.get("Content-Encoding", "identity") != "identity":
        raise ValueError("Encoded range response")
    if len(body) != length:
        raise ValueError("Incomplete HTTP range response")
    return body


def http_fetch(port, sizes):
    connection = http.client.HTTPConnection("127.0.0.1", port)

    def fetch(name, offset, length):
        connection.request("GET", "/" + name, headers={"Range": f"bytes={offset}-{offset + length - 1}",
                                                       "Accept-Encoding": "identity"})
        response = connection.getresponse()
        # Bound reads even when the server ignores Range and returns the whole file.
        body = response.read(length + 1)
        try:
            return validate_range(response.status, response.headers, body, offset, length, sizes[name])
        finally:
            response.close()
            connection.close()
    return fetch


# ----------------------------------------------------------------------------- path 3

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def timed_get(url, timeout=20):
    """One serial read-only request. Returns (status, bytes, milliseconds, body)."""
    if "ssd-api.jpl.nasa.gov" in url and "set a contact" in USER_AGENT:
        raise ValueError("Set --contact before making JPL requests")
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    start = time.perf_counter()
    try:
        with urllib.request.build_opener(NoRedirect).open(request, timeout=timeout) as response:
            body = response.read()
            status = response.status
    except urllib.error.HTTPError as error:
        body, status = error.read(), error.code
    except (urllib.error.URLError, TimeoutError) as error:
        return None, 0, (time.perf_counter() - start) * 1000, str(error).encode()
    return status, len(body), (time.perf_counter() - start) * 1000, body


def summarise(values):
    values = sorted(values)
    return {"n": len(values), "min_ms": values[0], "median_ms": values[len(values) // 2], "max_ms": values[-1]}


def live_probe(name, url, repeats, pause):
    """Serial requests with a pause. Stops at the first non-200, as CelesTrak's policy requires."""
    times, statuses, size = [], [], 0
    for _ in range(repeats):
        status, nbytes, ms, _ = timed_get(url)
        statuses.append(status)
        if status != 200:
            break
        times.append(ms)
        size = nbytes
        time.sleep(pause)
    return {"name": name, "url": url, "statuses": statuses, "bytes": size,
            "first_request_ms": times[0] if times else None,
            "later_requests": summarise(times[1:]) if len(times) > 1 else None}


def edge_round_trip(repeats=10):
    """Steady-state and first-request time to a Cloudflare edge: the cost of one static read."""
    host, path = "www.cloudflare.com", "/cdn-cgi/trace"
    first = None
    steady = []
    connection = http.client.HTTPSConnection(host, timeout=20)
    for i in range(repeats):
        start = time.perf_counter()
        connection.request("GET", path, headers={"User-Agent": USER_AGENT})
        connection.getresponse().read()
        ms = (time.perf_counter() - start) * 1000
        if i == 0:
            first = ms
        else:
            steady.append(ms)
        time.sleep(0.3)
    connection.close()
    return {"host": host, "first_request_ms_with_tls": first, "reused_connection": summarise(steady)}


# ----------------------------------------------------------------------------- harness

def memory_fetch(data, pages):
    blob = {"data.bin": data, "pages.bin": b"".join(pages)}
    return lambda name, offset, length: blob[name][offset:offset + length]


def check_vectors(vectors):
    for case in vectors["normalise"]:
        assert normalise(case["input"]) == case["key"], case
    slugs = set(vectors["legacy_slugs"])
    ledger = Path(__file__).resolve().parent.parent / "docs/data/catalogue-id-ledger.jsonl"
    seeded = {r["key"] for r in map(json.loads, ledger.read_text().splitlines()) if r["ns"] == "legacy_seed"}
    assert slugs <= seeded, f"legacy slugs the ledger does not bind: {sorted(slugs - seeded)}"
    for case in vectors["queries"]:
        assert route_query(case["input"], slugs) == case["route"], case
    for case in vectors["search"]:
        got = classify_query(case["input"], slugs)
        assert got == {k: v for k, v in case.items() if k != "input"}, (case, got)
    assert any(c["route"] == "choose_namespace" and not c["designation"] for c in vectors["search"])
    for case in vectors["availability"]:
        assert availability(**case["input"]) == case["state"], case
    routing = vectors["routing"]
    ids = [routing["base"] + i * routing["step"] for i in range(routing["rows"])]
    data, pages, root = build_blocks(ids)
    store = StaticStore(memory_fetch(data, pages))
    for i in routing["found"]:
        assert lookup_id(store, root, routing["rows"], ids[i])[0] == ids[i], i
    for sid in routing["absent_offsets"]:
        assert lookup_id(store, root, routing["rows"], routing["base"] + sid) is None, sid
    assert lookup_id(store, root, routing["rows"], routing["base"] + routing["rows"] * routing["step"]) is None
    assert store.reads <= 2 * (len(routing["found"]) + len(routing["absent_offsets"]) + 1)


def build_local_index(inputs):
    """Real OpenNGC names plus the real comet identity, as in the D0 benchmark."""
    import csv
    db = sqlite3.connect(":memory:")
    db.execute("CREATE TABLE aliases (key TEXT, object_id TEXT, PRIMARY KEY(key,object_id)) WITHOUT ROWID")
    rows = set()
    for name in ("NGC.csv", "addendum.csv"):
        with (inputs / name).open() as stream:
            for row in csv.DictReader(stream, delimiter=";"):
                oid = "openngc:" + row["Name"]
                names = [row["Name"]] + ([ "M" + row["M"] ] if row["M"] else [])
                names += row["Identifiers"].split(",") + row["Common names"].split(",")
                rows.update((normalise(n), oid) for n in names if n.strip())
    comet = json.loads((inputs / "comet.json").read_text())["object"]
    rows.add((normalise(comet["prefix"] + "/" + comet["des"]), "jpl:" + comet["spkid"]))
    db.executemany("INSERT INTO aliases VALUES (?,?)", sorted(rows))
    return db, sorted(rows)


def run(inputs, rows, live, repeats):
    vectors = json.loads((Path(__file__).resolve().parent.parent / "docs/data/catalogue-paths-vectors.json").read_text())
    check_vectors(vectors)
    rng = random.Random(20261010)
    out = {"environment": {"platform": platform.platform(), "python": platform.python_version(),
                           "sqlite": sqlite3.sqlite_version},
           "method": "Laptop measurements. Path 1 is local. Path 2 reads over loopback HTTP and adds modelled network time. "
                     "Path 3 is real internet time from this machine. None of this is a phone measurement."}
    # Path 1: real OpenNGC aliases and the real comet, queried the way the app would.
    db, aliases = build_local_index(inputs)
    assert local_search(db, "C/2025 R3") == local_search(db, "c2025r3") and local_search(db, "m31")[0].startswith("openngc:")
    keys = [a[0] for a in aliases]
    exact_times, prefix_times = [], []
    for _ in range(2000):
        key = rng.choice(keys)
        start = time.perf_counter()
        local_search(db, key)
        exact_times.append((time.perf_counter() - start) * 1000)
        start = time.perf_counter()
        local_search(db, key[:rng.randint(2, min(len(key), 6))])
        prefix_times.append((time.perf_counter() - start) * 1000)
    out["local_index"] = {"aliases": len(aliases), "queries": 2000, "exact_then_prefix": summarise(exact_times),
                          "prefix_only_short": summarise(prefix_times)}
    # Path 2: a store of `rows` synthetic rows with 64-bit ids above the JavaScript safe integer limit.
    base = 10 ** 18
    ids = [base + i * 17 for i in range(rows)]
    data, pages, root = build_blocks(ids)
    with tempfile.TemporaryDirectory(prefix="astr-paths-") as scratch:
        (Path(scratch) / "data.bin").write_bytes(data)
        (Path(scratch) / "pages.bin").write_bytes(b"".join(pages))
        server = serve(scratch)
        store = StaticStore(http_fetch(server.server_address[1], {"data.bin": len(data), "pages.bin": sum(map(len, pages))}))
        for i in (0, BLOCK_ROWS - 1, BLOCK_ROWS, PAGE_FENCES * BLOCK_ROWS, rows - 1):
            assert lookup_id(store, root, rows, base + i * 17)[0] == base + i * 17
        assert lookup_id(store, root, rows, base - 1) is None
        assert lookup_id(store, root, rows, base + 1) is None
        assert lookup_id(store, root, rows, base + rows * 17) is None
        store.reads = store.bytes = 0
        queries = [base + rng.randrange(rows) * 17 for _ in range(500)]
        times = []
        for q in queries:
            start = time.perf_counter()
            lookup_id(store, root, rows, q)
            times.append((time.perf_counter() - start) * 1000)
        server.shutdown()
        out["static_blocks"] = {"synthetic_rows": rows, "queries": len(queries),
                                "reads_per_lookup": store.reads / len(queries),
                                "bytes_per_lookup": store.bytes / len(queries),
                                "loopback_time": summarise(times), "root_bytes_cached": len(root) * 8,
                                "gaia_scale_manifest": manifest_size(1_811_709_771)}
    if live:
        edge = edge_round_trip()
        out["edge_round_trip"] = edge
        per_read = edge["reused_connection"]["median_ms"]
        out["static_blocks"]["modelled_total_ms"] = {
            "per_read_ms": per_read, "two_reads_ms": 2 * per_read,
            "two_reads_with_new_connection_ms": 2 * per_read + edge["first_request_ms_with_tls"] - per_read}
        with (inputs / "gaia-sample.csv").open() as stream:
            next(stream)
            sample = [line.split(",")[0] for line in stream][:200]
        gaia = sample[0]
        tap = lambda base, **q: base + urllib.parse.urlencode(q)
        vizier = "https://tapvizier.cds.unistra.fr/TAPVizieR/tap/sync?"
        esa = "https://gea.esac.esa.int/tap-server/tap/sync?"
        simbad = "https://simbad.cds.unistra.fr/simbad/sim-tap/sync?"
        probes = [
            ("jpl_sbdb_comet", "https://ssd-api.jpl.nasa.gov/sbdb.api?sstr=" + urllib.parse.quote("C/2025 R3")),
            ("cds_sesame_name", "https://cds.unistra.fr/cgi-bin/nph-sesame/-oI/SNV?M31"),
            ("cds_vizier_gaia_id", tap(vizier, request="doQuery", lang="ADQL", format="csv",
                                       query=f'SELECT "Source","RA_ICRS","DE_ICRS","Gmag" FROM "I/355/gaiadr3" WHERE "Source"={gaia}')),
            ("esa_gaia_archive_id", tap(esa, REQUEST="doQuery", LANG="ADQL", FORMAT="csv",
                                        QUERY=f"SELECT source_id,ra,dec,phot_g_mean_mag FROM gaiadr3.gaia_source WHERE source_id={gaia}")),
            ("celestrak_gp_iss", "https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=json"),
        ]
        # How many of 200 random Gaia DR3 sources does Simbad know by that identifier? One request.
        listed = ",".join(f"'Gaia DR3 {i}'" for i in sample)
        status, _, ms, body = timed_get(tap(simbad, request="doQuery", lang="adql", format="json",
                                            query=f"SELECT count(*) AS n FROM ident WHERE id IN ({listed})"))
        out["simbad_gaia_coverage"] = {"sampled_random_gaia_ids": len(sample), "status": status, "milliseconds": ms,
                                       "known_to_simbad": json.loads(body)["data"][0][0] if status == 200 else None}
        out["live"] = [live_probe(n, u, 1 if n.startswith(("celestrak", "jpl")) else repeats, 1.0) for n, u in probes]
    return out


def check_corruption():
    with sqlite3.connect(":memory:") as db:
        db.execute("CREATE TABLE aliases (key TEXT, object_id TEXT, PRIMARY KEY(key,object_id)) WITHOUT ROWID")
        db.executemany("INSERT INTO aliases VALUES (?,?)", [("TEST", "exact"), ("TESTA", "other"), ("TESTB", "other")])
        assert local_search(db, "test") == ["exact", "other"]
    ids = [10**18 + i * 17 for i in range(4000)]
    data, pages, root = build_blocks(ids)
    for target in ("pages.bin", "data.bin"):
        base_fetch = memory_fetch(data, pages)
        def damaged(name, offset, length):
            raw = base_fetch(name, offset, length)
            return raw[:-1] if name == target else raw
        try:
            lookup_id(StaticStore(damaged), root, len(ids), ids[100])
        except ValueError:
            pass
        else:
            raise AssertionError("Corruption became a miss")
    assert validate_range(206, {"Content-Range": "bytes 0-2/3"}, b"abc", 0, 3, 3) == b"abc"
    for status, headers, body in [(200, {}, b"abc"), (206, {"Content-Range": "bytes 1-3/4"}, b"abc"),
                                  (206, {"Content-Range": "bytes 0-2/3"}, b"ab"),
                                  (206, {"Content-Range": "bytes 0-2/3", "Content-Encoding": "gzip"}, b"abc")]:
        try:
            validate_range(status, headers, body, 0, 3, 3)
        except ValueError:
            pass
        else:
            raise AssertionError("Invalid range accepted")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="run offline contract and corruption checks only")
    parser.add_argument("--contact", help="real contact address for live service requests")
    parser.add_argument("--inputs", type=Path, help="folder with gaia-sample.csv (see the D0 report)")
    parser.add_argument("--rows", type=int, default=5_000_000)
    parser.add_argument("--live", action="store_true", help="make small read-only requests to CDS, JPL and CelesTrak")
    parser.add_argument("--repeats", type=int, default=5)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    if args.check:
        check_vectors(json.loads((Path(__file__).resolve().parent.parent / "docs/data/catalogue-paths-vectors.json").read_text()))
        check_corruption()
        print("ok   Python catalogue contracts and corruption checks")
        raise SystemExit(0)
    if not args.inputs or not args.output:
        parser.error("--inputs and --output are required for benchmarks")
    if args.live and not args.contact:
        parser.error("--live requires --contact")
    if args.contact:
        USER_AGENT = f"Astr-D0-prototype/0.1 ({args.contact})"
    if args.repeats < 1:
        parser.error("--repeats must be positive")
    if args.rows < 2 * PAGE_FENCES * BLOCK_ROWS:
        parser.error("--rows must cover at least two second-level pages for the boundary checks")
    result = run(args.inputs, args.rows, args.live, args.repeats)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))
