"""Tests for scripts/zone_ground/offset_confirmation_inputs.py (quick task 261213-1h0).

Everything here is offline. The one real fetch (natural_inputs.fetch, verdict_inputs.fetch and the curl call under
it) is patched to fail loudly for the whole run, every run gets an injected `get` returning synthetic CAMS
responses, and the holdout is a handful of plain dicts so no test needs the 750 MB release.
"""

import copy
import hashlib
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock
from urllib.parse import parse_qs, urlparse

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / "zone_ground"))

import natural_inputs  # noqa: E402
import offset_confirmation_inputs as oci  # noqa: E402
import offset_confirmation_prereg as ocp  # noqa: E402
import verdict_inputs as vi  # noqa: E402

ROOT = HERE.parent
HOST = "air-quality-api.open-meteo.com"
D1, D2, D3 = "2025-08-01", "2025-08-02", "2025-08-03"
K_CACHED = (D1, 100, -250)
K_FETCHED_A = (D1, 101, -250)
K_FETCHED_B = (D1, 102, -251)
K_NULL_HOUR = (D2, 103, -252)
K_FAILS = (D3, 104, -253)


def no_network(*args, **kwargs):
    raise AssertionError(f"the network was used: {args!r}")


def committed_document():
    return json.loads((ROOT / ocp.PREREG_RELATIVE).read_text())


def synthetic_rows():
    return [
        {"readingId": "r1", "hour": f"{D1}T03:00", "aerosol_key": K_CACHED},
        {"readingId": "r2", "hour": f"{D1}T04:00", "aerosol_key": K_CACHED},
        {"readingId": "r3", "hour": f"{D1}T05:00", "aerosol_key": K_FETCHED_A},
        {"readingId": "r4", "hour": f"{D1}T06:00", "aerosol_key": K_FETCHED_B},
        {"readingId": "r5", "hour": f"{D2}T05:00", "aerosol_key": K_NULL_HOUR},
        {"readingId": "r6", "hour": f"{D3}T05:00", "aerosol_key": K_FAILS},
    ]


def cached_context():
    values = {(K_CACHED, f"{D1}T03:00"): 0.10, (K_CACHED, f"{D1}T04:00"): 0.11}
    return values, {K_CACHED}


class Case(unittest.TestCase):
    def setUp(self):
        # vi.fetch itself stays real: it is the code under test, and the curl call beneath it is what fails loudly
        for owner, name in ((natural_inputs, "fetch"), (vi.subprocess, "check_output")):
            patcher = mock.patch.object(owner, name, no_network)
            patcher.start()
            self.addCleanup(patcher.stop)
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.dir = Path(self.tmp.name)
        self.cache = self.dir / "cache"
        self.receipt_path = self.dir / "receipt.json"


class FakeGet:
    """Synthetic CAMS responses for the requested locations; records every URL it is asked for."""

    def __init__(self, fail_days=(), null_lats=(), fail_first_n=0):
        self.urls = []
        self.fail_days = set(fail_days)
        self.null_lats = set(null_lats)
        self.fail_first_n = fail_first_n

    def __call__(self, url):
        self.urls.append(url)
        query = parse_qs(urlparse(url).query)
        day = query["start_date"][0]
        if day in self.fail_days or len(self.urls) <= self.fail_first_n:
            raise OSError("simulated outage")
        blocks = []
        for lat, lon in zip(query["latitude"][0].split(","), query["longitude"][0].split(","), strict=True):
            values = [0.2] * 24
            if lat in self.null_lats:
                values = [None] * 24
            blocks.append({"latitude": float(lat), "longitude": float(lon), "utc_offset_seconds": 0,
                           "hourly": {"time": [f"{day}T{h:02d}:00" for h in range(24)],
                                      "aerosol_optical_depth": values}})
        return json.dumps(blocks if len(blocks) > 1 else blocks[0]).encode()


def null_lat_of(key):
    return f"{key[1] * .4:.1f}"


class RunCase(Case):
    def run_it(self, get, rows=None, caps=None, sleeps=None, receipt_path=None):
        values, keys = cached_context()
        sleeps = [] if sleeps is None else sleeps
        return oci.run(committed_document(), rows or synthetic_rows(), values, keys, self.cache,
                       receipt_path or self.receipt_path, commit="a" * 40, commit_date="2026-12-13T10:00:00+00:00",
                       code_commit="b" * 40, get=get, sleep=sleeps.append, caps=caps,
                       clock=lambda: "2026-12-13T11:00:00Z")

    def receipt(self):
        return json.loads(self.receipt_path.read_text())


class CapTests(RunCase):
    def test_the_http_cap_raises_before_the_request_that_would_pass_it(self):
        counter = oci.CappedCounter()
        for _ in range(oci.MAX_HTTP_REQUESTS):
            counter.charge("cams-global", 1)
        calls = []
        getter = oci.CheckedAcquirer(calls.append, counter, vi.Pacer(sleep=lambda s: None)).getter("cams-global", 1)
        with self.assertRaises(vi.CapExceeded):
            getter(f"https://{HOST}/v1/air-quality?x=1")
        self.assertEqual([], calls)
        self.assertEqual(oci.MAX_HTTP_REQUESTS, sum(counter.http.values()))

    def test_the_unit_cap_raises_before_a_batch_that_would_pass_it(self):
        counter = oci.CappedCounter()
        for _ in range(37):
            counter.charge("cams-global", 16)       # 592 units
        calls = []
        getter = oci.CheckedAcquirer(calls.append, counter, vi.Pacer(sleep=lambda s: None)).getter("cams-global", 9)
        with self.assertRaises(vi.CapExceeded):
            getter(f"https://{HOST}/v1/air-quality?x=1")
        self.assertEqual([], calls)
        self.assertEqual(592, counter.total)
        counter.charge("cams-global", 8)             # exactly 600 still fits
        self.assertEqual(600, counter.total)

    def test_the_constants_equal_the_preregistration(self):
        doc = committed_document()
        oci.check_against_prereg(doc)
        self.assertEqual((400, 600, 0.2, 0.15, HOST),
                         (oci.MAX_HTTP_REQUESTS, oci.MAX_LOCATION_UNITS, vi.SPACING_SECONDS, vi.PER_UNIT_SECONDS,
                          oci.ALLOWED_HOST))

    def test_a_mismatch_between_a_constant_and_the_preregistration_raises(self):
        for mutate in (lambda d: d["aerosolAcquisition"]["caps"].__setitem__("httpRequests", 399),
                       lambda d: d["aerosolAcquisition"]["caps"].__setitem__("locationUnits", 599),
                       lambda d: d["aerosolAcquisition"]["spacing"].__setitem__("minimumSeconds", 0.25),
                       lambda d: d["aerosolAcquisition"]["spacing"].__setitem__("secondsPerLocationUnit", 0.2),
                       lambda d: d["aerosolAcquisition"].__setitem__("host", "archive-api.open-meteo.com")):
            doc = committed_document()
            mutate(doc)
            with self.assertRaises(oci.RunError):
                oci.check_against_prereg(doc)

    def test_a_run_never_accepts_a_cap_above_the_preregistered_one(self):
        with self.assertRaises(oci.RunError):
            self.run_it(FakeGet(), caps=(401, 600))
        with self.assertRaises(oci.RunError):
            self.run_it(FakeGet(), caps=(400, 601))
        self.assertFalse(self.receipt_path.exists())

    def test_a_cap_that_binds_mid_run_stops_the_run_and_records_it(self):
        get = FakeGet()
        with self.assertRaises(oci.RunError):
            self.run_it(get, caps=(1, 600))
        receipt = self.receipt()
        self.assertEqual("aborted", receipt["status"])
        self.assertTrue(receipt["requests"]["capBound"])
        self.assertEqual(1, len(get.urls))
        self.assertLessEqual(receipt["requests"]["http"], 1)


class HostTests(Case):
    GOOD = f"https://{HOST}/v1/air-quality?latitude=40.0&longitude=-100.0"

    def test_the_one_allowed_host_passes(self):
        oci.assert_request_allowed(self.GOOD)
        oci.assert_request_allowed(f"https://{HOST}:443/v1/air-quality?a=1")

    def test_every_other_url_is_refused(self):
        bad = ("http://air-quality-api.open-meteo.com/v1/air-quality",
               "https://archive-api.open-meteo.com/v1/archive",
               "https://historical-forecast-api.open-meteo.com/v1/forecast",
               "https://www.spaceweather.gc.ca/solar_flux_data/daily_flux_values/fluxtable.txt",
               f"https://{HOST}.example.org/v1/air-quality",
               f"https://user@{HOST}/v1/air-quality",
               f"https://user:pass@{HOST}/v1/air-quality",
               f"https://{HOST}:8443/v1/air-quality",
               f"https://{HOST}/v1/other",
               f"https://{HOST}/v1/air-quality/../x",
               "https://astr-zones.example.workers.dev/health",
               "https://api.astr.app/zones",
               "file:///etc/passwd")
        for url in bad:
            with self.assertRaises(oci.RequestRefused, msg=url):
                oci.assert_request_allowed(url)

    def test_a_refusal_is_not_charged_not_sent_and_not_retried(self):
        counter = oci.CappedCounter()
        calls = []
        acquirer = oci.CheckedAcquirer(calls.append, counter, vi.Pacer(sleep=lambda s: None))

        def loader(day, locations, directory, get):
            get("https://astr-zones.example.workers.dev/health")
            raise AssertionError("not reached")

        attempts = []

        def counting_loader(day, locations, directory, get):
            attempts.append(1)
            return loader(day, locations, directory, get)

        with self.assertRaises(oci.RequestRefused):
            vi.acquire_api("cams-global", [(D1, 1, 1)], counting_loader, self.cache, acquirer, [], [])
        self.assertEqual(1, len(attempts))
        self.assertEqual([], calls)
        self.assertEqual(0, counter.total)
        self.assertEqual(0, sum(counter.http.values()))

    def test_the_refusal_is_not_a_retryable_error(self):
        self.assertFalse(issubclass(oci.RequestRefused, vi.RETRYABLE))

    def test_the_default_fetch_refuses_before_touching_the_network(self):
        for url in ("https://archive-api.open-meteo.com/v1/archive", "https://api.astr.app/zones"):
            with self.assertRaises(oci.RequestRefused):
                oci.default_get(url)


class RedirectTests(Case):
    def test_the_fetch_rejects_a_redirect_after_one_curl_call_that_cannot_follow_it(self):
        url = f"https://{HOST}/v1/air-quality?latitude=1&longitude=2"
        with mock.patch.object(vi.subprocess, "check_output", return_value=b"Moved\n302") as curl:
            with self.assertRaisesRegex(OSError, "HTTP 200"):
                oci.default_get(url)
        curl.assert_called_once()
        arguments = curl.call_args.args[0]
        self.assertIn("--disable", arguments)
        self.assertEqual("=https", arguments[arguments.index("--proto") + 1])
        for forbidden in ("-L", "--location", "--location-trusted", "--max-redirs", "--proto-redir"):
            self.assertNotIn(forbidden, arguments)
        self.assertEqual(url, arguments[arguments.index("--url") + 1])

    def test_a_successful_body_is_returned_unchanged(self):
        with mock.patch.object(vi.subprocess, "check_output", return_value=b"{}\n200"):
            self.assertEqual(b"{}", oci.default_get(f"https://{HOST}/v1/air-quality?a=1"))


class PlanTests(Case):
    def test_only_the_missing_keys_are_planned(self):
        plan = oci.plan_acquisition(synthetic_rows(), {K_CACHED})
        self.assertEqual(sorted({K_FETCHED_A, K_FETCHED_B, K_NULL_HOUR, K_FAILS}), plan["missingKeys"])
        self.assertEqual(natural_inputs.batch_groups(plan["missingKeys"], len(plan["missingKeys"])), plan["batches"])
        self.assertEqual(3, plan["requests"])           # one request per UTC day
        self.assertEqual(4, plan["units"])
        self.assertTrue(plan["fits"])

    def test_no_url_is_planned_for_a_cached_key(self):
        plan = oci.plan_acquisition(synthetic_rows(), {K_CACHED, K_FETCHED_A, K_FETCHED_B, K_NULL_HOUR, K_FAILS})
        self.assertEqual([], plan["batches"])
        self.assertEqual(0, plan["requests"])

    def test_a_plan_that_does_not_fit_the_caps_is_an_error(self):
        rows = [{"readingId": f"x{i}", "hour": f"2025-{1 + i // 28:02d}-{1 + i % 28:02d}T01:00",
                 "aerosol_key": (f"2025-{1 + i // 28:02d}-{1 + i % 28:02d}", i, i)} for i in range(401)]
        with self.assertRaises(oci.RunError):
            oci.require_fit(oci.plan_acquisition(rows, set()))

    def test_the_worst_case_with_one_retry_each_is_reported(self):
        plan = oci.plan_acquisition(synthetic_rows(), {K_CACHED})
        self.assertEqual(2 * plan["requests"], plan["worstCaseRequests"])
        self.assertEqual(2 * plan["units"], plan["worstCaseUnits"])


class RunTests(RunCase):
    def test_only_the_planned_urls_are_requested(self):
        get = FakeGet(fail_days={D3})
        self.run_it(get)
        plan = oci.plan_acquisition(synthetic_rows(), {K_CACHED})
        planned = {natural_inputs.request_json(day, locations) for day, locations in plan["batches"]}
        self.assertEqual(planned, set(get.urls))
        self.assertEqual({HOST}, {urlparse(url).hostname for url in get.urls})

    def test_each_report_is_matched_or_excluded_with_a_counted_reason_and_never_defaulted(self):
        get = FakeGet(fail_days={D3}, null_lats={null_lat_of(K_NULL_HOUR)})
        self.run_it(get)
        receipt = self.receipt()
        rows = {row["readingId"]: row for row in receipt["rows"]}
        self.assertEqual("cache", rows["r1"]["source"])
        self.assertEqual(0.10, rows["r1"]["aod550"])
        self.assertEqual("fetched", rows["r3"]["source"])
        self.assertEqual(0.2, rows["r3"]["aod550"])
        self.assertEqual("aod-missing", rows["r5"]["exclusion"])
        self.assertIsNone(rows["r5"]["aod550"])
        self.assertEqual("request-failed", rows["r6"]["exclusion"])
        self.assertIsNone(rows["r6"]["aod550"])
        for row in rows.values():
            self.assertEqual(row["exclusion"] is None, row["aod550"] is not None)
        self.assertEqual({"cache": 2, "fetched": 2}, receipt["counts"]["matchedBySource"])
        self.assertEqual({"aod-missing": 1, "request-failed": 1}, receipt["counts"]["excludedByReason"])
        self.assertEqual(6, receipt["counts"]["matched"] + receipt["counts"]["excluded"])

    def test_a_cached_key_with_a_missing_hour_is_aod_missing_not_defaulted(self):
        values, keys = cached_context()
        del values[(K_CACHED, f"{D1}T04:00")]
        oci.run(committed_document(), synthetic_rows(), values, keys, self.cache, self.receipt_path,
                commit="a" * 40, commit_date="2026-12-13T10:00:00+00:00", code_commit="b" * 40, get=FakeGet(),
                sleep=lambda s: None, clock=lambda: "2026-12-13T11:00:00Z")
        rows = {row["readingId"]: row for row in self.receipt()["rows"]}
        self.assertEqual("aod-missing", rows["r2"]["exclusion"])
        self.assertIsNone(rows["r2"]["aod550"])

    def test_a_request_that_always_fails_is_attempted_exactly_twice(self):
        get = FakeGet(fail_days={D1, D2, D3})
        self.run_it(get, rows=[synthetic_rows()[2]])
        self.assertEqual(2, len(get.urls))
        self.assertEqual(2, self.receipt()["requests"]["http"])

    def test_a_request_that_fails_once_then_succeeds_is_attempted_twice(self):
        get = FakeGet(fail_first_n=1)
        self.run_it(get, rows=[synthetic_rows()[2]])
        self.assertEqual(2, len(get.urls))
        receipt = self.receipt()
        self.assertEqual("fetched", receipt["rows"][0]["source"])
        self.assertEqual(0, receipt["counts"]["excluded"])

    def test_every_real_request_is_followed_by_a_sleep_of_at_least_the_preregistered_spacing(self):
        get = FakeGet()
        sleeps = []
        self.run_it(get, sleeps=sleeps)
        plan = oci.plan_acquisition(synthetic_rows(), {K_CACHED})
        self.assertEqual(len(get.urls), len(sleeps))
        expected = sorted(max(0.2, 0.15 * len(locations)) for _, locations in plan["batches"])
        self.assertEqual(expected, sorted(sleeps))

    def test_a_cache_hit_consumes_no_cap_and_sleeps_nothing(self):
        plan = oci.plan_acquisition(synthetic_rows(), {K_CACHED})
        self.cache.mkdir(parents=True)
        seed = FakeGet()
        for day, locations in plan["batches"]:
            url = natural_inputs.request_json(day, locations)
            (self.cache / (hashlib.sha256(url.encode()).hexdigest() + ".json")).write_bytes(seed(url))
        get = FakeGet()
        sleeps = []
        self.run_it(get, sleeps=sleeps)
        self.assertEqual([], get.urls)
        self.assertEqual([], sleeps)
        receipt = self.receipt()
        self.assertEqual(0, receipt["requests"]["http"])
        self.assertEqual(0, receipt["requests"]["units"])
        self.assertEqual(len(plan["batches"]), receipt["requests"]["cacheHits"])

    def test_the_receipt_is_written_as_started_before_the_first_request(self):
        seen = []

        def get(url):
            seen.append(json.loads(self.receipt_path.read_text())["status"])
            return FakeGet()(url)

        self.run_it(get)
        self.assertTrue(seen)
        self.assertEqual({"started"}, set(seen))
        self.assertEqual("complete", self.receipt()["status"])

    def test_a_second_run_is_refused_and_sends_nothing(self):
        self.run_it(FakeGet())
        before = self.receipt_path.read_text()
        again = FakeGet()
        with self.assertRaises(oci.RunError):
            self.run_it(again)
        self.assertEqual([], again.urls)
        self.assertEqual(before, self.receipt_path.read_text())

    def test_a_run_that_raises_midway_leaves_an_aborted_receipt_and_a_rerun_is_refused(self):
        calls = []

        def get(url):
            calls.append(url)
            if len(calls) == 2:
                raise RuntimeError("the machine went to sleep")
            return FakeGet()(url)

        with self.assertRaises(RuntimeError):
            self.run_it(get)
        receipt = self.receipt()
        self.assertEqual("aborted", receipt["status"])
        self.assertIn("went to sleep", receipt["reason"])
        again = FakeGet()
        with self.assertRaises(oci.RunError):
            self.run_it(again)
        self.assertEqual([], again.urls)

    def test_five_early_failures_abort_the_run_and_record_it(self):
        rows = [{"readingId": f"x{i}", "hour": f"2025-08-{1 + i:02d}T01:00", "aerosol_key": (f"2025-08-{1 + i:02d}", i, i)}
                for i in range(8)]
        get = FakeGet(fail_days={f"2025-08-{1 + i:02d}" for i in range(8)})
        with self.assertRaises(oci.RunError):
            oci.run(committed_document(), rows, {}, set(), self.cache, self.receipt_path, commit="a" * 40,
                    commit_date="2026-12-13T10:00:00+00:00", code_commit="b" * 40, get=get, sleep=lambda s: None,
                    clock=lambda: "2026-12-13T11:00:00Z")
        self.assertEqual(5, len(get.urls))
        self.assertEqual("aborted", self.receipt()["status"])
        self.assertTrue(self.receipt()["requests"]["aborted"])


class CheckTests(RunCase):
    def setUp(self):
        super().setUp()
        self.document = committed_document()
        self.get = FakeGet(fail_days={D3}, null_lats={null_lat_of(K_NULL_HOUR)})
        self.run_it(self.get)
        self.good = self.receipt()
        # the synthetic holdout has 6 rows, not 395, and a different fingerprint: relax only those two entries
        self.document["holdout"]["expectedRows"] = 6
        self.document["holdout"]["rowIdsSha256"] = ocp.row_ids_fingerprint(synthetic_rows())

    def problems(self, receipt, **extra):
        return oci.check_receipt(receipt, self.document, "a" * 40, "2026-12-13T10:00:00+00:00", **extra)

    def tampered(self, mutate):
        receipt = copy.deepcopy(self.good)
        mutate(receipt)
        return self.problems(receipt)

    def test_an_intact_receipt_passes_with_no_network(self):
        self.assertEqual([], self.problems(self.good))

    def test_it_also_passes_when_the_cache_files_are_present_and_rederives_the_rows(self):
        earlier = [{"api": "cams-global", "request": natural_inputs.request_json(K_CACHED[0], [K_CACHED[1:]]),
                    "file": "earlier.json"}]
        self.cache.mkdir(exist_ok=True)
        block = {"latitude": K_CACHED[1] * .4, "longitude": K_CACHED[2] * .4, "utc_offset_seconds": 0,
                 "hourly": {"time": [f"{D1}T{h:02d}:00" for h in range(24)],
                            "aerosol_optical_depth": [0.10 if h == 3 else 0.11 if h == 4 else 0.3 for h in range(24)]}}
        (self.cache / "earlier.json").write_text(json.dumps(block))
        self.assertEqual([], self.problems(self.good, earlier_log=earlier, cache_dir=self.cache))

    def test_a_missing_cache_is_skipped_not_a_failure(self):
        self.assertEqual([], self.problems(self.good, earlier_log=[], cache_dir=self.dir / "nowhere"))

    def test_a_changed_cache_file_is_named(self):
        name = self.good["requestsLog"][0]["file"]
        (self.cache / name).write_bytes(b"changed")
        problems = self.problems(self.good, earlier_log=[], cache_dir=self.cache)
        self.assertTrue(any(name in problem for problem in problems), problems)

    def test_units_over_the_cap_are_named(self):
        self.assertTrue(any("units" in p for p in self.tampered(lambda r: r["requests"].__setitem__("units", 601))))

    def test_requests_over_the_cap_are_named(self):
        self.assertTrue(any("requests" in p for p in self.tampered(lambda r: r["requests"].__setitem__("http", 401))))

    def test_a_foreign_host_in_the_log_is_named(self):
        def mutate(receipt):
            receipt["requestsLog"][0]["request"] = "https://archive-api.open-meteo.com/v1/archive?a=1"
        self.assertTrue(any("host" in p or "allowed" in p for p in self.tampered(mutate)))

    def test_a_row_count_that_is_not_the_holdout_is_named(self):
        def mutate(receipt):
            receipt["rows"].pop()
        self.assertTrue(any("rows" in p for p in self.tampered(mutate)))

    def test_rows_whose_hash_differs_are_named(self):
        def mutate(receipt):
            receipt["rows"][0]["aod550"] = 0.99
        self.assertTrue(any("rowsSha256" in p for p in self.tampered(mutate)))

    def test_counts_that_do_not_add_up_are_named(self):
        def mutate(receipt):
            receipt["counts"]["matched"] += 1
        self.assertTrue(any("matched" in p for p in self.tampered(mutate)))

    def test_a_status_that_is_not_complete_is_named(self):
        for status in ("started", "aborted"):
            self.assertTrue(any("status" in p for p in self.tampered(lambda r, s=status: r.__setitem__("status", s))))

    def test_a_run_that_started_before_the_preregistration_commit_is_named(self):
        def mutate(receipt):
            receipt["startedAt"] = "2026-12-13T09:59:59Z"
        self.assertTrue(any("before" in p for p in self.tampered(mutate)))

    def test_a_different_preregistration_commit_is_named(self):
        def mutate(receipt):
            receipt["preregistrationCommit"] = "c" * 40
        self.assertTrue(any("preregistration" in p for p in self.tampered(mutate)))

    def test_a_matched_row_with_no_value_is_named(self):
        def mutate(receipt):
            receipt["rows"][0]["aod550"] = None
        self.assertTrue(self.tampered(mutate))


if __name__ == "__main__":
    unittest.main()
