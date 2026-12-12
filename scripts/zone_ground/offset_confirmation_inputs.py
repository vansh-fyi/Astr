#!/usr/bin/env python3
"""Acquire, once and under hard caps, the missing CAMS aerosol of the offset-confirmation holdout (quick task 261213-1h0).

The design is docs/data/verdict/offset-confirmation-prereg.json, committed alone before this script could run. The
script refuses to run unless that file is committed and unmodified and every input and model file still hashes to
the recorded value. It rebuilds the 395-report holdout with scripts/verdict_bias_diagnostic.py (imported, not
copied), checks it against the preregistered row-id fingerprint, and requests from air-quality-api.open-meteo.com
only the CAMS grid-day values that the earlier acquisition cache does not already hold.

Network rules: one host (air-quality-api.open-meteo.com) and nothing else, never the Cloudflare Worker or an Astr host;
at most 400 HTTP requests and 600 location units counting retries; at least max(0.2 s, 0.15 s per location unit)
after every real request; each failed request retried once; redirects refused; responses cached by the sha256 of
the URL. The receipt is written as "started" before the first request, so --run refuses to run a second time even
after an interrupted or aborted run. A report whose aerosol hour is missing is excluded and counted (aod-missing
or request-failed); no value is ever defaulted.

The aerosol is an archive of forecasts, not a reanalysis.

Usage:
    python3 scripts/zone_ground/offset_confirmation_inputs.py --plan    # planned requests and units, no network, no writes
    python3 scripts/zone_ground/offset_confirmation_inputs.py --run     # the one capped acquisition (network)
    python3 scripts/zone_ground/offset_confirmation_inputs.py --check   # validate the committed receipt, no network
"""

import argparse
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import time
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path
from types import SimpleNamespace
from urllib.parse import urlparse

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(ROOT / "scripts"))

import natural_inputs  # noqa: E402
import offset_confirmation_prereg as ocp  # noqa: E402
import verdict_bias_diagnostic as diagnostic  # noqa: E402
import verdict_inputs as vi  # noqa: E402
from natural_inputs import batch_groups, load_aod  # noqa: E402
from verdict_inputs import (Acquirer, CapExceeded, Pacer, RequestCounter, RunError,  # noqa: E402,F401
                            acquire_api)
from verdict_prereg import PreregError  # noqa: E402

API = "cams-global"
RECEIPT_RELATIVE = "docs/data/verdict/offset-confirmation-aerosol.json"
SCRIPT_RELATIVE = "scripts/zone_ground/offset_confirmation_inputs.py"
TEST_RELATIVE = "scripts/test_offset_confirmation_inputs.py"
ALLOWED_HOST = ocp.ALLOWED_HOST
ALLOWED_PATH = "/v1/air-quality"
MAX_HTTP_REQUESTS = ocp.MAX_HTTP_REQUESTS
MAX_LOCATION_UNITS = ocp.MAX_LOCATION_UNITS
RETRY_LIMIT = 1
EXCLUSION_CODES = ("aod-missing", "request-failed")
RECEIPT_VERSION = 1


class RequestRefused(Exception):
    """A URL is not the one allowed host, scheme, port, path and form. Deliberately not a ValueError or an OSError,
    so the retry that wraps a failed request cannot swallow it."""


def utc_now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def parse_time(text):
    return datetime.fromisoformat(text.replace("Z", "+00:00"))


# ------------------------------------------------------------------------------------------- network and caps


def assert_request_allowed(url):
    """Raise RequestRefused unless url is https on exactly the one allowed host, port absent or 443, with no
    credentials, on exactly the air-quality path. Checked before the counter is charged and before any request."""
    try:
        parsed = urlparse(url)
        port = parsed.port
    except ValueError as error:
        raise RequestRefused(f"unreadable URL {url!r}") from error
    if (parsed.scheme != "https" or parsed.hostname != ALLOWED_HOST or parsed.username or parsed.password
            or port not in (None, 443) or parsed.path != ALLOWED_PATH):
        raise RequestRefused(f"request refused (only https://{ALLOWED_HOST}{ALLOWED_PATH} is allowed): "
                             f"{parsed.scheme}://{parsed.hostname}{parsed.path}")


def default_get(url):
    """The one real fetch: the URL is checked against the single allowed host, then fetched by curl without
    following redirects and accepting only HTTP 200."""
    assert_request_allowed(url)
    return vi.fetch(url)


class CappedCounter(RequestCounter):
    """RequestCounter that also caps the total number of HTTP requests, retries included. Raises CapExceeded before
    the request that would pass either cap; nothing is charged when it raises."""

    def __init__(self, max_http=MAX_HTTP_REQUESTS, max_units=MAX_LOCATION_UNITS):
        super().__init__(per_api=max_units, total=max_units)
        self.max_http = max_http

    def charge(self, api, units):
        if sum(self.http.values()) + 1 > self.max_http:
            raise CapExceeded(f"{sum(self.http.values())} + 1 HTTP requests would pass the cap {self.max_http}")
        super().charge(api, units)


class CheckedAcquirer(Acquirer):
    """Acquirer whose getter checks the URL before the counter is charged, so a refused URL costs nothing."""

    def getter(self, api, units):
        charged = super().getter(api, units)

        def checked(url):
            assert_request_allowed(url)
            return charged(url)
        return checked


def check_against_prereg(document):
    """Raise RunError unless every constant in this script equals the committed preregistration."""
    try:
        acquisition = document["aerosolAcquisition"]
        expected = {
            "httpRequests": (acquisition["caps"]["httpRequests"], MAX_HTTP_REQUESTS),
            "locationUnits": (acquisition["caps"]["locationUnits"], MAX_LOCATION_UNITS),
            "minimumSeconds": (acquisition["spacing"]["minimumSeconds"], vi.SPACING_SECONDS),
            "secondsPerLocationUnit": (acquisition["spacing"]["secondsPerLocationUnit"], vi.PER_UNIT_SECONDS),
            "host": (acquisition["host"], ALLOWED_HOST),
            "allowedHosts": (acquisition["allowedHosts"], [ALLOWED_HOST]),
            "path": (acquisition["path"], ALLOWED_PATH),
            "url": (natural_inputs.AOD_URL, f"https://{ALLOWED_HOST}{ALLOWED_PATH}"),
        }
    except (KeyError, TypeError) as error:
        raise RunError(f"the preregistration's aerosolAcquisition is incomplete: {error!r}") from error
    for name, (committed, here) in expected.items():
        if committed != here:
            raise RunError(f"{name}: the preregistration has {committed!r} but this script has {here!r}")


# --------------------------------------------------------------------------------------------- plan and classify


def plan_acquisition(rows, cached_keys, caps=None):
    """The missing grid-day keys, their batches, the planned requests and units, the worst case with one retry of
    every batch, and whether the plan fits the caps."""
    max_http, max_units = caps or (MAX_HTTP_REQUESTS, MAX_LOCATION_UNITS)
    keys = {row["aerosol_key"] for row in rows}
    missing = sorted(keys - set(cached_keys))
    batches = batch_groups(missing, len(missing))
    requests = len(batches)
    units = sum(len(locations) for _, locations in batches)
    return {"gridDayKeys": len(keys), "alreadyCached": len(keys & set(cached_keys)), "missingKeys": missing,
            "batches": batches, "requests": requests, "units": units,
            "worstCaseRequests": 2 * requests, "worstCaseUnits": 2 * units,
            "fits": requests <= max_http and units <= max_units}


def require_fit(plan, caps=None):
    if not plan["fits"]:
        max_http, max_units = caps or (MAX_HTTP_REQUESTS, MAX_LOCATION_UNITS)
        raise RunError(f"the plan ({plan['requests']} requests, {plan['units']} units) does not fit the caps "
                       f"({max_http}, {max_units}); no cap is raised")


def classify(rows, values, response_keys, cached_keys):
    """One entry per report: matched (source cache or fetched, with its value), aod-missing (a response arrived but
    holds no value for the hour) or request-failed (no response for the key). Nothing is ever defaulted."""
    result = []
    for row in rows:
        key, hour = tuple(row["aerosol_key"]), row["hour"]
        entry = {"readingId": row["readingId"], "hour": hour, "aerosolKey": list(key), "source": None,
                 "aod550": None, "exclusion": None}
        if key not in response_keys:
            entry["exclusion"] = "request-failed"
        else:
            value = values.get((key, hour))
            entry["source"] = "cache" if key in cached_keys else "fetched"
            if value is None:
                entry["exclusion"] = "aod-missing"
            else:
                entry["aod550"] = value
        result.append(entry)
    return result


def rows_sha256(rows):
    return hashlib.sha256(json.dumps(rows, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def summarize(classified):
    matched = [entry for entry in classified if entry["exclusion"] is None]
    excluded = Counter(entry["exclusion"] for entry in classified if entry["exclusion"])
    return {"matched": len(matched),
            "matchedBySource": dict(sorted(Counter(entry["source"] for entry in matched).items())),
            "excluded": sum(excluded.values()), "excludedByReason": dict(sorted(excluded.items()))}


# ----------------------------------------------------------------------------------------------------- the run


def _write(path, receipt, exclusive=False):
    text = json.dumps(receipt, indent=2, sort_keys=True, ensure_ascii=False) + "\n"
    path = Path(path)
    if exclusive:
        with path.open("x", encoding="utf-8") as stream:    # refuses if the receipt already exists
            stream.write(text)
        return
    descriptor, name = tempfile.mkstemp(dir=path.parent, prefix=path.name, suffix=".tmp")
    with os.fdopen(descriptor, "w", encoding="utf-8") as stream:
        stream.write(text)
    os.replace(name, path)


def _aod_loader(day, locations, directory, get):
    return load_aod(day, locations, directory, get=get)


def run(document, rows, cached_values, cached_keys, cache_dir, receipt_path, *, commit, commit_date, code_commit,
        get=default_get, sleep=time.sleep, caps=None, clock=utc_now):
    """The single capped acquisition over an already-built holdout. Returns the final receipt.

    The receipt is created as "started" before the first request and finalised in a finally block as "complete" or
    "aborted", so no later run is possible until a person removes it."""
    check_against_prereg(document)
    max_http, max_units = caps or (MAX_HTTP_REQUESTS, MAX_LOCATION_UNITS)
    if max_http > MAX_HTTP_REQUESTS or max_units > MAX_LOCATION_UNITS:
        raise RunError(f"caps ({max_http}, {max_units}) are above the preregistered ({MAX_HTTP_REQUESTS}, "
                       f"{MAX_LOCATION_UNITS})")
    receipt_path, cache_dir = Path(receipt_path), Path(cache_dir)
    if receipt_path.exists():
        raise RunError(f"{receipt_path} already exists: the one run has been made. Removing it is a deliberate "
                       "human action outside this script.")
    plan = plan_acquisition(rows, cached_keys)      # the plan must fit the preregistered caps, whatever caps tighten the run
    require_fit(plan)
    cache_dir.mkdir(parents=True, exist_ok=True)

    receipt = {
        "version": RECEIPT_VERSION, "status": "started", "reason": None,
        "preregistrationCommit": commit, "preregistrationCommitDate": commit_date, "codeCommit": code_commit,
        "startedAt": clock(), "finishedAt": None,
        "caps": {"httpRequests": max_http, "locationUnits": max_units},
        "spacing": {"minimumSeconds": vi.SPACING_SECONDS, "secondsPerLocationUnit": vi.PER_UNIT_SECONDS},
        "retryLimit": RETRY_LIMIT, "host": ALLOWED_HOST,
        "holdout": {"rows": len(rows), "rowIdsSha256": ocp.row_ids_fingerprint(rows), "gridDayKeys": plan["gridDayKeys"],
                    "alreadyCached": plan["alreadyCached"], "missing": len(plan["missingKeys"])},
        "requests": {"planned": plan["requests"], "plannedUnits": plan["units"], "http": 0, "units": 0,
                     "cacheHits": 0, "failed": 0, "capBound": False, "aborted": False},
        "failedRequests": [], "requestsLog": [], "counts": None, "rows": None, "rowsSha256": None,
    }
    _write(receipt_path, receipt, exclusive=True)

    counter = CappedCounter(max_http, max_units)
    acquirer = CheckedAcquirer(get, counter, Pacer(sleep=sleep))
    failures, log = [], []
    values = {}
    cap_hit = aborted = False
    status, reason = "aborted", "interrupted before the acquisition finished"
    classified = None
    try:
        values, cap_hit, aborted = acquire_api(API, plan["missingKeys"], _aod_loader, cache_dir, acquirer, failures, log)
        for entry in log:
            entry["bytes"] = (cache_dir / entry["file"]).stat().st_size
        if aborted:
            raise RunError(f"the first {vi.BREAKER_FAILURES} requests all failed; stopped to protect the free tier. "
                           f"First failures: {failures[:vi.BREAKER_FAILURES]}")
        if cap_hit:
            raise RunError(f"a cap would have been passed ({counter.total} units, {sum(counter.http.values())} requests "
                           f"of {max_units}, {max_http}); stopped. No cap is loosened and no second run is made.")
        response_keys = set(cached_keys) | set(values)
        merged = dict(cached_values)
        for key, hours in values.items():
            for hour, value in hours.items():
                merged[(key, hour)] = value
        classified = classify(rows, merged, response_keys, set(cached_keys))
        status, reason = "complete", None
    except BaseException as error:
        reason = f"{type(error).__name__}: {error}"
        raise
    finally:
        receipt.update({
            "status": status, "reason": reason, "finishedAt": clock(),
            "requests": {"planned": plan["requests"], "plannedUnits": plan["units"],
                         "http": sum(counter.http.values()), "units": counter.total,
                         "cacheHits": sum(1 for entry in log if entry["cached"]), "failed": len(failures),
                         "capBound": bool(cap_hit), "aborted": aborted},
            "failedRequests": failures, "requestsLog": log,
        })
        if classified is not None:
            receipt.update({"counts": {**summarize(classified), "rows": len(classified)}, "rows": classified,
                            "rowsSha256": rows_sha256(classified)})
        _write(receipt_path, receipt)
    return receipt


# ------------------------------------------------------------------------------------------------------ check


def check_receipt(receipt, document, commit, commit_date, earlier_log=None, cache_dir=None):
    """Problems found validating a receipt against the preregistration (empty list when sound). No network. Cache
    files are read only when present; a missing cache is skipped, not a failure."""
    problems = []

    def bad(message):
        problems.append(message)

    if receipt.get("status") != "complete":
        bad(f"status is {receipt.get('status')!r}, not 'complete'")
    if receipt.get("version") != RECEIPT_VERSION:
        bad("version is not the one this script writes")
    if receipt.get("preregistrationCommit") != commit:
        bad(f"preregistration commit {receipt.get('preregistrationCommit')!r} is not {commit!r}")
    if receipt.get("preregistrationCommitDate") != commit_date:
        bad("preregistration commit date does not match the commit")
    try:
        if parse_time(receipt["startedAt"]) < parse_time(commit_date):
            bad("the run started before the preregistration commit")
    except (KeyError, TypeError, ValueError):
        bad("startedAt is missing or unreadable")
    acquisition = document["aerosolAcquisition"]
    if receipt.get("caps") != {"httpRequests": acquisition["caps"]["httpRequests"],
                               "locationUnits": acquisition["caps"]["locationUnits"]}:
        bad("caps differ from the preregistration")
    requests = receipt.get("requests", {})
    if not isinstance(requests.get("http"), int) or requests["http"] > MAX_HTTP_REQUESTS:
        bad(f"requests over the cap {MAX_HTTP_REQUESTS}: {requests.get('http')!r}")
    if not isinstance(requests.get("units"), int) or requests["units"] > MAX_LOCATION_UNITS:
        bad(f"units over the cap {MAX_LOCATION_UNITS}: {requests.get('units')!r}")
    if requests.get("capBound") or requests.get("aborted"):
        bad("the run was cap-bound or aborted")
    if receipt.get("host") != ALLOWED_HOST:
        bad(f"host {receipt.get('host')!r} is not {ALLOWED_HOST}")

    log = receipt.get("requestsLog", [])
    for entry in log:
        try:
            assert_request_allowed(entry["request"])
        except (RequestRefused, KeyError) as error:
            bad(f"a logged request is not on the allowed host: {error}")
        if entry.get("api") != API:
            bad(f"a logged request has api {entry.get('api')!r}")
    real = sum(1 for entry in log if not entry.get("cached"))
    if real > requests.get("http", 0):
        bad("more real requests are logged than the HTTP count")

    rows = receipt.get("rows")
    expected_rows = document["holdout"]["expectedRows"]
    if not isinstance(rows, list) or len(rows) != expected_rows:
        bad(f"rows: {len(rows) if isinstance(rows, list) else rows!r} is not {expected_rows}")
        return problems
    if ocp.row_ids_fingerprint(rows) != document["holdout"]["rowIdsSha256"]:
        bad("the receipt rows are not the preregistered holdout (row-id fingerprint)")
    if rows_sha256(rows) != receipt.get("rowsSha256"):
        bad("rowsSha256 does not match the rows")
    for entry in rows:
        matched = entry["exclusion"] is None
        if matched and (not isinstance(entry["aod550"], (int, float)) or entry["aod550"] < 0
                        or entry["source"] not in ("cache", "fetched")):
            bad(f"a matched row has no valid value: {entry['readingId']}")
        if not matched and (entry["aod550"] is not None or entry["exclusion"] not in EXCLUSION_CODES):
            bad(f"an excluded row carries a value or an unknown reason: {entry['readingId']}")
    summary = summarize(rows)
    counts = receipt.get("counts") or {}
    for name, value in summary.items():
        if counts.get(name) != value:
            bad(f"counts.{name} {counts.get(name)!r} is not {value!r}")
    if counts.get("matched", 0) + counts.get("excluded", 0) != expected_rows:
        bad(f"matched plus excluded is not {expected_rows}")
    holdout = receipt.get("holdout", {})
    if holdout.get("rows") != expected_rows or holdout.get("rowIdsSha256") != document["holdout"]["rowIdsSha256"]:
        bad("holdout identity in the receipt differs from the preregistration")

    problems += _check_cache(receipt, rows, earlier_log, cache_dir)
    return problems


def _check_cache(receipt, rows, earlier_log, cache_dir):
    if cache_dir is None:
        return []
    cache_dir, problems = Path(cache_dir), []
    log = receipt.get("requestsLog", [])
    present = []
    for entry in log:
        path = cache_dir / entry["file"]
        if not path.is_file():
            continue
        present.append(entry)
        data = path.read_bytes()
        if hashlib.sha256(data).hexdigest() != entry["sha256"] or len(data) != entry["bytes"]:
            problems.append(f"cache file {entry['file']} differs from its recorded sha256 or size")
    earlier = list(earlier_log or [])
    earlier_present = all((cache_dir / entry["file"]).is_file() for entry in earlier)
    if problems or len(present) != len(log) or not earlier_present:
        return problems                      # incomplete local cache: skipped, not a failure
    old_values, old_keys = diagnostic.aerosol_from_log(earlier, cache_dir)
    new_values, new_keys = diagnostic.aerosol_from_log(log, cache_dir)
    values = {**old_values, **new_values}
    expected = classify([{"readingId": r["readingId"], "hour": r["hour"], "aerosol_key": tuple(r["aerosolKey"])}
                         for r in rows], values, old_keys | new_keys, old_keys)
    if expected != rows:
        problems.append("the receipt rows differ from the rows re-derived from the cache files")
    return problems


def _git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root, text=True).strip()


def commit_date_of(commit, root=ROOT):
    return _git(root, "show", "-s", "--format=%cI", commit)


def check(root=ROOT):
    """--check: the committed receipt against the committed preregistration, no network. Returns the problems."""
    root = Path(root)
    document, commit = ocp.load_document(root)
    path = root / RECEIPT_RELATIVE
    if not path.is_file():
        return [f"{RECEIPT_RELATIVE} is missing"]
    receipt = json.loads(path.read_text())
    problems = check_receipt(receipt, document, commit, commit_date_of(commit, root),
                             earlier_log=json.loads((root / "docs/data/verdict/acquisition-receipts.json")
                                                    .read_text())["requestsLog"],
                             cache_dir=root / "data/zones/ground/verdict")
    try:
        receipt_commit = _git(root, "log", "-1", "--format=%H", "--", RECEIPT_RELATIVE)
        if receipt_commit:
            _git(root, "merge-base", "--is-ancestor", commit, receipt_commit)
    except subprocess.CalledProcessError:
        problems.append("the preregistration commit is not an ancestor of the receipt commit")
    return problems


# --------------------------------------------------------------------------------------------- the real context


def load_holdout_context(root=ROOT):
    """Everything a run or a score needs, after every guard. No network, and it does not depend on the acquisition
    having happened. Raises PreregError or RunError when a guard fails."""
    root = Path(root)
    document, commit = ocp.load_document(root)
    ocp.verify_inputs_unchanged(document, root)
    paths = vi.default_paths(root)
    earlier_document, _ = vi.startup_guard(root)
    vi.verify_inputs(earlier_document, paths, root)
    issues = vi.check_outputs(paths.out_dir, paths.cache_dir)
    if issues:
        raise RunError("historical inputs failed validation: " + " | ".join(issues))
    regions = json.loads((root / "docs/data/zones/regions.json").read_text(encoding="utf-8"))
    frozen = diagnostic.frozen_rows(paths)
    _, sqm_offset, chart_offset = diagnostic.fit_offsets(frozen, regions)
    constants = document["frozenConstants"]
    for name, found, committed in (("sqmOffset", sqm_offset, constants["sqmOffset"]["value"]),
                                   ("chartOffset", chart_offset, constants["chartOffset"]["value"])):
        if abs(found - committed) > 1e-12:
            raise RunError(f"the re-derived {name} {found!r} differs from the preregistered {committed!r}")
    earlier_log = json.loads((paths.out_dir / "acquisition-receipts.json").read_text())["requestsLog"]
    cached_values, cached_keys = diagnostic.aerosol_from_log(earlier_log, paths.cache_dir)
    rows, counts = diagnostic.build_holdout(paths, earlier_document, frozen, regions, cached_values)
    ocp.check_holdout(document, rows, counts)
    viewed = sum(row["aerosol"] is not None for row in rows)
    if viewed != document["holdout"]["expectedPreviouslyViewedMatched"]:
        raise RunError(f"{viewed} reports have an earlier aerosol value, not the preregistered "
                       f"{document['holdout']['expectedPreviouslyViewedMatched']}")
    return SimpleNamespace(root=root, document=document, commit=commit, commit_date=commit_date_of(commit, root),
                           paths=paths, earlier_document=earlier_document, regions=regions, frozen=frozen,
                           rows=rows, counts=counts, cached_values=cached_values, cached_keys=cached_keys,
                           earlier_log=earlier_log, sqm_offset=sqm_offset, chart_offset=chart_offset)


def require_code_committed(root=ROOT):
    """The script and its tests committed and unmodified. Returns the commit of the script."""
    commit = ocp.require_committed(Path(root) / SCRIPT_RELATIVE, root)
    ocp.require_committed(Path(root) / TEST_RELATIVE, root)
    return commit


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--plan", action="store_true", help="print the planned requests and units; no network, no writes")
    group.add_argument("--run", action="store_true", help="the one capped acquisition (network)")
    group.add_argument("--check", action="store_true", help="validate the committed receipt; no network")
    args = parser.parse_args(argv)
    try:
        if args.check:
            problems = check(ROOT)
            if problems:
                print("offset confirmation aerosol check failed:\n  " + "\n  ".join(problems), file=sys.stderr)
                return 1
            print("ok")
            return 0
        context = load_holdout_context(ROOT)
        plan = plan_acquisition(context.rows, context.cached_keys)
        if args.plan:
            summary = {name: plan[name] for name in ("gridDayKeys", "alreadyCached", "requests", "units",
                                                     "worstCaseRequests", "worstCaseUnits", "fits")}
            summary.update(caps={"httpRequests": MAX_HTTP_REQUESTS, "locationUnits": MAX_LOCATION_UNITS},
                           missingKeys=len(plan["missingKeys"]), host=ALLOWED_HOST,
                           seconds=round(sum(max(vi.SPACING_SECONDS, vi.PER_UNIT_SECONDS * len(locations))
                                             for _, locations in plan["batches"]), 1),
                           hosts=sorted({urlparse(natural_inputs.request_json(day, locations)).hostname
                                         for day, locations in plan["batches"]}))
            print(json.dumps(summary, indent=2, sort_keys=True))
            return 0 if plan["fits"] else 1
        code_commit = require_code_committed(ROOT)
        receipt = run(context.document, context.rows, context.cached_values, context.cached_keys,
                      context.paths.cache_dir, ROOT / RECEIPT_RELATIVE, commit=context.commit,
                      commit_date=context.commit_date, code_commit=code_commit)
        print(json.dumps({"status": receipt["status"], "requests": receipt["requests"],
                          "counts": receipt["counts"]}, indent=2, sort_keys=True))
        return 0
    except (PreregError, RunError, CapExceeded, RequestRefused) as error:
        print(f"offset confirmation aerosol acquisition stopped: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
