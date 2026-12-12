"""Tests for scripts/zone_ground/verdict_inputs.py (plan 14.1-16, D-28, D-29).

Everything here is offline. natural_inputs.fetch (the one function that would reach a host) is patched to
raise for the whole run, and every test that needs a response injects its own `get`. The tests cover the
seeded Set B selection, the weather response validation and cache, the request caps, the trailing flux mean,
the Moon illumination, the release binary search, the startup guard and one small end-to-end run over
synthetic inputs.
"""

import copy
import csv
import datetime as dt
import hashlib
import json
import math
import random
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock
from urllib.parse import parse_qs, urlparse

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / "zone_ground"))

import h3  # noqa: E402

import natural_inputs  # noqa: E402
import verdict_inputs as vi  # noqa: E402
import verdict_prereg as vp  # noqa: E402

ROOT = HERE.parent
REAL_PREREG = ROOT / vp.PREREG_RELATIVE


def committed_document():
    return json.loads(REAL_PREREG.read_text())


def no_network(url):
    raise AssertionError(f"the network was used for {url}")


class OfflineCase(unittest.TestCase):
    """Every test runs with the one real fetch function made to fail loudly."""

    def setUp(self):
        patcher = mock.patch.object(natural_inputs, "fetch", no_network)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.dir = Path(self.tmp.name)


# ---------------------------------------------------------------------------------------------- selection


def raw_row(ident, lat=40.0, lon=-100.0, date="2024-03-10", time="06:00", chart="3", cloud="clear",
            elevation="100.0", sqm=""):
    return {"ID": str(ident), "Latitude": str(lat), "Longitude": str(lon), "Elevation(m)": elevation,
            "UTDate": date, "UTTime": time, "LimitingMag": chart, "SQMReading": sqm, "CloudCover": cloud}


def fake_altitudes(utc, lat, lon):
    """Deterministic stand-in ephemeris: Sun mostly below -18, Moon above or below 0 by a hash of the place."""
    digest = int(hashlib.sha256(f"{lat:.6f}{lon:.6f}".encode()).hexdigest()[:8], 16)
    sun = -30.0 if digest % 10 else -10.0
    moon = -20.0 + (digest // 10) % 41
    return sun, moon


class FakeRelease:
    """Release stand-in: zone from the cell key, coverage by cell centre latitude as the real release does."""

    def resolve(self, cell):
        lat = h3.cell_to_latlng(cell)[0]
        if not -65.0 <= lat <= 75.0:
            return vi.Resolution(None, None, None, "outside-coverage")
        zone = 1 + (int(cell, 16) // 7) % 9
        return vi.Resolution(zone, zone * 0.5, "release-stored", None)


def synthetic_reports(count, seed=7, year=2024):
    rng = random.Random(seed)
    clouds = ["clear", "1/4 of sky", "1/2 of sky", "over 1/2 of sky"]
    reports = []
    for index in range(count):
        row = raw_row(1000 + index, lat=round(rng.uniform(-60, 70), 4), lon=round(rng.uniform(-170, 170), 4),
                      date=f"2024-{rng.randint(1, 12):02d}-{rng.randint(1, 28):02d}", cloud=rng.choice(clouds),
                      chart=str(rng.randint(1, 7)))
        reports.append(vi.parse_report(year, row))
    return reports


class SelectionTests(OfflineCase):
    def select(self, reports, target=3, seed=20261212, altitudes=fake_altitudes):
        return vi.select_set_b(reports, FakeRelease(), seed=seed, target=target, altitudes=altitudes)

    def signature(self, selection, n):
        return sorted(report["readingId"] for report in vi.take(selection.strata, n))

    def test_same_seed_gives_the_same_reports_on_every_run(self):
        reports = synthetic_reports(600)
        first = self.select(reports)
        second = self.select(reports)
        self.assertEqual(self.signature(first, 3), self.signature(second, 3))
        self.assertGreater(len(self.signature(first, 3)), 20)

    def test_input_order_does_not_change_the_selection(self):
        reports = synthetic_reports(600)
        shuffled = reports[:]
        random.Random(99).shuffle(shuffled)
        self.assertEqual(self.signature(self.select(reports), 3), self.signature(self.select(shuffled), 3))

    def test_a_different_seed_changes_the_selection(self):
        reports = synthetic_reports(600)
        self.assertNotEqual(self.signature(self.select(reports, seed=1), 3),
                            self.signature(self.select(reports, seed=2), 3))

    def test_never_more_than_the_target_per_stratum_and_all_in_a_stratum_when_fewer(self):
        reports = synthetic_reports(600)
        selection = self.select(reports)
        self.assertTrue(selection.strata)
        for key, members in selection.strata.items():
            taken = [report for report in vi.take(selection.strata, 3) if report["stratum"] == key]
            self.assertEqual(len(taken), min(3, len(members)), key)
        small = self.select(reports, target=1)
        self.assertLessEqual(len(vi.take(small.strata, 1)), 48)
        self.assertEqual(len(vi.take(small.strata, 1)), len(small.strata))

    def test_a_stratum_has_cloud_moon_hemisphere_and_zone_band(self):
        selection = self.select(synthetic_reports(600))
        clouds = {"clear", "1/4 of sky", "1/2 of sky", "over 1/2 of sky"}
        for cloud, moon, hemisphere, band in selection.strata:
            self.assertIn(cloud, clouds)
            self.assertIn(moon, {"up", "down"})
            self.assertIn(hemisphere, {"north", "south"})
            self.assertIn(band, {"1-3", "4-6", "7-9"})
        self.assertLessEqual(len(selection.strata), 48)

    def test_only_reports_passing_the_set_b_filters_are_selected(self):
        good = [vi.parse_report(2024, raw_row(100 + i, lat=40.0 + i / 10, lon=-100.0)) for i in range(5)]
        bad = [
            vi.parse_report(2024, raw_row(10, chart="0")),
            vi.parse_report(2024, raw_row(11, chart="-9999")),
            vi.parse_report(2024, raw_row(12, chart="8")),
            vi.parse_report(2024, raw_row(13, cloud="overcast")),
            vi.parse_report(2024, raw_row(14, lat=0.0, lon=0.0)),
            vi.parse_report(2024, raw_row(15, lat=95.0)),
            vi.parse_report(2024, raw_row(16, date="2026-01-01")),
            vi.parse_report(2024, raw_row(17, date="2022-12-31")),
            vi.parse_report(2024, raw_row(18, date="not-a-date")),
        ]
        selection = self.select(good + bad, target=40, altitudes=lambda utc, lat, lon: (-30.0, -30.0))
        selected = {report["readingId"] for report in vi.take(selection.strata, 40)}
        self.assertTrue(selected.isdisjoint(report["readingId"] for report in bad))
        self.assertEqual(len(selected), len({report["readingId"] for report in good}))
        filtered = selection.population["filtered"]
        for name in ("chart", "cloud", "coordinates", "time"):
            self.assertGreater(filtered.get(name, 0), 0, name)

    def test_the_sun_gate_is_minus_18_at_or_below(self):
        reports = [vi.parse_report(2024, raw_row(i, lat=30 + i, lon=-90.0)) for i in range(40)]
        sun_values = {}

        def altitudes(utc, lat, lon):
            sun = -18.0 if round(lat) % 3 == 0 else (-17.99 if round(lat) % 3 == 1 else -40.0)
            sun_values[round(lat)] = sun
            return sun, -30.0

        selection = vi.select_set_b(reports, FakeRelease(), seed=1, target=40, altitudes=altitudes)
        for report in vi.take(selection.strata, 40):
            self.assertLessEqual(sun_values[round(report["lat"])], -18.0)
        self.assertGreater(selection.population["filtered"].get("sun", 0), 0)
        exactly = [r for r in vi.take(selection.strata, 40) if sun_values[round(r["lat"])] == -18.0]
        self.assertTrue(exactly, "a Sun exactly at -18.0 is retained")

    def test_an_exact_duplicate_and_an_uncovered_cell_are_counted_not_selected(self):
        first = vi.parse_report(2024, raw_row(1, lat=40.0, lon=-100.0))
        twin = vi.parse_report(2024, raw_row(2, lat=40.0, lon=-100.0))
        polar = vi.parse_report(2024, raw_row(3, lat=80.0, lon=10.0))
        selection = self.select([first, twin, polar], target=40, altitudes=lambda utc, lat, lon: (-30.0, -30.0))
        self.assertEqual(len(vi.take(selection.strata, 40)), 1)
        codes = sorted(code for _, code in selection.excluded)
        self.assertEqual(codes, ["duplicate", "outside-coverage"])

    def test_the_order_within_a_stratum_is_the_sha256_of_the_id_and_the_seed(self):
        reports = [vi.parse_report(2024, raw_row(i, lat=40.0 + i * 0.01, lon=-100.0)) for i in range(30)]
        selection = self.select(reports, target=40)
        for members in selection.strata.values():
            digests = [hashlib.sha256(f"{report['readingId']}20261212".encode()).hexdigest() for report in members]
            self.assertEqual(digests, sorted(digests))


class CapShrinkTests(OfflineCase):
    def strata(self, per_stratum, days):
        strata = {}
        index = 0
        for stratum in range(4):
            members = []
            for _ in range(per_stratum):
                index += 1
                cell = h3.latlng_to_cell(10.0 + index * 0.05, 20.0, 8)
                members.append({"readingId": f"r{index}", "h3": cell, "day": f"2024-01-{(index % days) + 1:02d}",
                                "stratum": (stratum,)})
            strata[(stratum,)] = members
        return strata

    def test_no_shrink_when_the_units_fit(self):
        strata = self.strata(10, 28)
        n, info = vi.choose_target(strata, 10, cap=1500)
        self.assertEqual(n, 10)
        self.assertFalse(info["capBound"])

    def test_the_target_shrinks_evenly_by_floor_when_the_cap_binds(self):
        strata = self.strata(100, 28)
        units_at_target = len(vi.location_units(vi.take(strata, 40)))
        self.assertGreater(units_at_target, 100)
        n, info = vi.choose_target(strata, 40, cap=100)
        self.assertTrue(info["capBound"])
        self.assertEqual(info["unitsAtTarget"], units_at_target)
        self.assertLessEqual(n, math.floor(40 * 100 / units_at_target))
        self.assertLessEqual(len(vi.location_units(vi.take(strata, n))), 100)
        self.assertEqual(info["targetUsed"], n)

    def test_the_counter_raises_before_exceeding_one_api_or_the_total(self):
        counter = vi.RequestCounter()
        counter.charge("era5", 1500)
        with self.assertRaises(vi.CapExceeded):
            counter.charge("era5", 1)
        self.assertEqual(counter.units["era5"], 1500)
        small = vi.RequestCounter(per_api=10, total=15)
        small.charge("a", 10)
        small.charge("b", 5)
        with self.assertRaises(vi.CapExceeded):
            small.charge("b", 1)
        self.assertEqual(small.total, 15)

    def test_the_caps_equal_the_committed_preregistration(self):
        acquisition = committed_document()["acquisition"]
        self.assertEqual(vi.MAX_REQUESTS_PER_API, acquisition["caps"]["perApiLocationUnits"])
        self.assertEqual(vi.MAX_REQUESTS_TOTAL, acquisition["caps"]["totalLocationUnits"])
        self.assertEqual(vi.SPACING_SECONDS, acquisition["spacingSeconds"])
        self.assertEqual((vi.MAX_REQUESTS_PER_API, vi.MAX_REQUESTS_TOTAL, vi.SPACING_SECONDS), (1500, 4500, 0.2))
        vi.check_against_prereg(committed_document())
        broken = committed_document()
        broken["acquisition"]["caps"]["perApiLocationUnits"] = 2000
        with self.assertRaises(ValueError):
            vi.check_against_prereg(broken)


# --------------------------------------------------------------------------------------------- weather


def weather_block(day, lat, lon, value=50, hours=24, **overrides):
    block = {"latitude": lat, "longitude": lon, "utc_offset_seconds": 0, "timezone": "GMT", "elevation": 120.0,
             "hourly": {"time": [f"{day}T{h:02d}:00" for h in range(hours)], "cloud_cover": [value] * hours}}
    block.update(overrides)
    return block


class WeatherTests(OfflineCase):
    day = "2024-03-10"
    locations = [(4000, -10000), (5100, 1000)]

    def getter(self, blocks):
        calls = []

        def get(url):
            calls.append(url)
            return json.dumps(blocks).encode()
        get.calls = calls
        return get

    def good_blocks(self):
        return [weather_block(self.day, 40.0, -100.0), weather_block(self.day, 51.0, 10.0, value=10)]

    def load(self, blocks, api="historical-forecast", directory=None):
        get = self.getter(blocks)
        directory = directory or self.dir
        return vi.load_weather(api, self.day, self.locations, directory, get), get

    def test_urls_name_the_host_one_day_hourly_cloud_cover_and_gmt(self):
        forecast = urlparse(vi.weather_url("historical-forecast", self.day, self.locations))
        archive = urlparse(vi.weather_url("era5", self.day, self.locations))
        self.assertEqual(forecast.hostname, "historical-forecast-api.open-meteo.com")
        self.assertEqual(archive.hostname, "archive-api.open-meteo.com")
        for url in (forecast, archive):
            query = parse_qs(url.query)
            self.assertEqual(query["hourly"], ["cloud_cover"])
            self.assertEqual(query["timezone"], ["GMT"])
            self.assertEqual(query["start_date"], [self.day])
            self.assertEqual(query["end_date"], [self.day])
            self.assertEqual(query["latitude"], ["40.00,51.00"])
            self.assertEqual(query["longitude"], ["-100.00,10.00"])
        self.assertEqual(parse_qs(archive.query)["models"], ["era5"])
        self.assertNotIn("models", parse_qs(forecast.query))
        with self.assertRaises(ValueError):
            vi.weather_url("worker", self.day, self.locations)

    def test_a_valid_response_is_cached_by_sha256_of_the_url_and_reused(self):
        (values, receipt), get = self.load(self.good_blocks())
        url = vi.weather_url("historical-forecast", self.day, self.locations)
        name = hashlib.sha256(url.encode()).hexdigest() + ".json"
        self.assertEqual(receipt["file"], name)
        self.assertEqual(receipt["request"], url)
        self.assertFalse(receipt["cached"])
        self.assertTrue((self.dir / name).is_file())
        self.assertEqual(receipt["sha256"], hashlib.sha256((self.dir / name).read_bytes()).hexdigest())
        self.assertEqual(values[(self.day, 4000, -10000)]["hours"][f"{self.day}T03:00"], 50.0)
        self.assertEqual(values[(self.day, 5100, 1000)]["elevation"], 120.0)
        (_, again), second = self.load(self.good_blocks())
        self.assertTrue(again["cached"])
        self.assertEqual(len(get.calls), 1)
        self.assertEqual(len(second.calls), 0)

    def test_a_response_that_is_not_utc_is_rejected_and_nothing_is_written(self):
        blocks = self.good_blocks()
        blocks[1]["utc_offset_seconds"] = 3600
        with self.assertRaises(ValueError):
            self.load(blocks)
        self.assertEqual(list(self.dir.iterdir()), [])

    def test_a_response_that_does_not_cover_the_requested_day_is_rejected(self):
        blocks = self.good_blocks()
        blocks[0] = weather_block("2024-03-11", 40.0, -100.0)
        with self.assertRaises(ValueError):
            self.load(blocks)
        self.assertEqual(list(self.dir.iterdir()), [])

    def test_non_finite_and_out_of_range_cloud_values_are_rejected(self):
        for bad in (float("nan"), float("inf"), -1, 100.5, 101, "50", True):
            blocks = self.good_blocks()
            blocks[0]["hourly"]["cloud_cover"][5] = bad
            with self.assertRaises(ValueError, msg=repr(bad)):
                self.load(blocks)
        self.assertEqual(list(self.dir.iterdir()), [])

    def test_a_different_location_count_is_rejected(self):
        with self.assertRaises(ValueError):
            self.load(self.good_blocks()[:1])
        with self.assertRaises(ValueError):
            self.load(self.good_blocks() + [weather_block(self.day, 1.0, 1.0)])
        self.assertEqual(list(self.dir.iterdir()), [])

    def test_a_response_for_another_place_is_rejected(self):
        blocks = self.good_blocks()
        blocks[0] = weather_block(self.day, 10.0, 10.0)
        with self.assertRaises(ValueError):
            self.load(blocks)

    def test_a_null_hour_is_kept_as_missing_not_filled(self):
        blocks = self.good_blocks()
        blocks[0]["hourly"]["cloud_cover"][7] = None
        (values, _), _ = self.load(blocks)
        hours = values[(self.day, 4000, -10000)]["hours"]
        self.assertIn(f"{self.day}T07:00", hours)
        self.assertIsNone(hours[f"{self.day}T07:00"])
        self.assertEqual(len(hours), 24)


# ---------------------------------------------------------------------------------------- flux and Moon


class FluxMoonTests(OfflineCase):
    def daily(self, start="2024-01-01", days=100, skip=()):
        first = dt.date.fromisoformat(start)
        table = {}
        for index in range(days):
            day = first + dt.timedelta(days=index)
            if day.isoformat() not in skip:
                table[day.isoformat()] = 100.0 + index
        return table

    def test_the_mean_is_over_the_30_days_ending_on_the_report_date(self):
        daily = self.daily()
        expected = sum(daily[(dt.date(2024, 3, 1) - dt.timedelta(days=k)).isoformat()] for k in range(30)) / 30
        self.assertAlmostEqual(vi.trailing_flux(daily, "2024-03-01"), expected)

    def test_a_lag_of_one_day_ends_the_window_the_day_before(self):
        daily = self.daily()
        expected = sum(daily[(dt.date(2024, 2, 29) - dt.timedelta(days=k)).isoformat()] for k in range(30)) / 30
        self.assertAlmostEqual(vi.trailing_flux(daily, "2024-03-01", lag_days=1), expected)

    def test_fewer_than_the_minimum_days_gives_none_and_never_a_fill(self):
        window = [(dt.date(2024, 3, 1) - dt.timedelta(days=k)).isoformat() for k in range(30)]
        enough = self.daily(skip=set(window[:6]))
        short = self.daily(skip=set(window[:7]))
        self.assertIsNotNone(vi.trailing_flux(enough, "2024-03-01"))
        self.assertIsNone(vi.trailing_flux(short, "2024-03-01"))
        self.assertIsNone(vi.trailing_flux({}, "2024-03-01"))
        self.assertIsNone(vi.trailing_flux(self.daily(start="2024-02-25", days=10), "2024-03-01"))

    def test_the_mean_over_the_present_days_only(self):
        window = [(dt.date(2024, 3, 1) - dt.timedelta(days=k)).isoformat() for k in range(30)]
        daily = self.daily(skip={window[3]})
        present = [daily[day] for day in window if day in daily]
        self.assertEqual(len(present), 29)
        self.assertAlmostEqual(vi.trailing_flux(daily, "2024-03-01"), sum(present) / 29)

    def test_moon_illumination_at_new_first_quarter_and_full_moon(self):
        utc = dt.timezone.utc
        self.assertLess(vi.moon_illumination(dt.datetime(2024, 4, 8, 18, 21, tzinfo=utc)), 0.02)
        self.assertGreater(vi.moon_illumination(dt.datetime(2024, 4, 24, 23, 49, tzinfo=utc)), 0.98)
        self.assertAlmostEqual(vi.moon_illumination(dt.datetime(2024, 4, 15, 19, 13, tzinfo=utc)), 0.5, delta=0.05)

    def test_moon_illumination_needs_an_aware_time_and_stays_in_range(self):
        with self.assertRaises(ValueError):
            vi.moon_illumination(dt.datetime(2024, 4, 8, 18, 21))
        for day in range(1, 29):
            value = vi.moon_illumination(dt.datetime(2024, 4, day, 3, 0, tzinfo=dt.timezone.utc))
            self.assertTrue(0.0 <= value <= 1.0)


# --------------------------------------------------------------------------------------------- release


REC = struct.Struct("<QBff3x")


def write_zones(path, records):
    ordered = sorted(records)
    with open(path, "wb") as stream:
        stream.write(struct.pack("<4sB3xQ", b"ASTR", 2, len(ordered)))
        for key, zone, radiance, r in ordered:
            stream.write(REC.pack(key, zone, radiance, r))


class ReleaseTests(OfflineCase):
    def test_binary_search_finds_every_record_and_none_for_an_absent_key(self):
        rng = random.Random(3)
        keys = sorted(rng.sample(range(10**9, 10**9 + 10**6), 700))
        records = [(key, 1 + key % 9, float(key % 50), (key % 1000) / 8.0) for key in keys]
        path = self.dir / "zones.bin"
        write_zones(path, records)
        for key, zone, _, r in records[::7] + [records[0], records[-1]]:
            found = vi.release_r(path, format(key, "x"))
            self.assertIsNotNone(found, key)
            self.assertEqual(found[0], zone)
            self.assertAlmostEqual(found[1], r, places=4)
        for absent in (keys[0] - 1, keys[-1] + 1, keys[10] + 1, 1, 2**63):
            if absent not in keys:
                self.assertIsNone(vi.release_r(path, format(absent, "x")), absent)

    def test_a_single_record_file_and_a_bad_header(self):
        path = self.dir / "one.bin"
        write_zones(path, [(77, 3, 1.0, 0.7)])
        self.assertEqual(vi.release_r(path, format(77, "x"))[0], 3)
        self.assertIsNone(vi.release_r(path, format(78, "x")))
        bad = self.dir / "bad.bin"
        bad.write_bytes(b"NOPE" + path.read_bytes()[4:])
        with self.assertRaises(ValueError):
            vi.release_r(bad, format(77, "x"))
        truncated = self.dir / "short.bin"
        truncated.write_bytes(path.read_bytes()[:-3])
        with self.assertRaises(ValueError):
            vi.release_r(truncated, format(77, "x"))

    def test_resolve_stored_implicit_and_outside_coverage(self):
        stored = h3.latlng_to_cell(51.5, -0.1, 8)
        absent = h3.latlng_to_cell(52.5, -0.1, 8)
        polar = h3.latlng_to_cell(80.0, 5.0, 8)
        southern = h3.latlng_to_cell(-70.0, 5.0, 8)
        path = self.dir / "zones.bin"
        write_zones(path, [(int(stored, 16), 6, 9.0, 12.0)])
        coverage = {"latMin": -65.0, "latMax": 75.0}
        release = vi.Release(path, coverage)
        found = release.resolve(stored)
        self.assertEqual((found.zone, found.rSource, found.reason), (6, "release-stored", None))
        self.assertAlmostEqual(found.r, 12.0, places=4)
        implicit = release.resolve(absent)
        self.assertEqual((implicit.zone, implicit.r, implicit.rSource, implicit.reason),
                         (1, 0.0, "implicit-zone-1-r0", None))
        for cell in (polar, southern):
            outside = release.resolve(cell)
            self.assertEqual((outside.zone, outside.r, outside.reason), (None, None, "outside-coverage"))
        self.assertEqual(release.resolve("not-a-cell").reason, "no-zone")


# ---------------------------------------------------------------------------------------- guards, reuse


class GuardTests(OfflineCase):
    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.dir, check=True, capture_output=True, text=True)

    def make_repo(self, model_text="model", recorded=None):
        self.git("init", "-q")
        self.git("config", "user.email", "test@example.com")
        self.git("config", "user.name", "Test")
        self.git("config", "commit.gpgsign", "false")
        model = self.dir / "model.py"
        model.write_text(model_text)
        document = committed_document()
        document["inputs"]["modelUnderTest"]["files"] = [
            {"path": "model.py", "sha256": recorded or hashlib.sha256(model_text.encode()).hexdigest()}]
        path = self.dir / vp.PREREG_RELATIVE
        path.parent.mkdir(parents=True)
        path.write_text(json.dumps(document, indent=2, sort_keys=True) + "\n")
        return path

    def commit_all(self):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "prereg")

    def test_a_committed_unmodified_design_with_matching_models_is_accepted(self):
        self.make_repo()
        self.commit_all()
        document, commit = vi.startup_guard(self.dir)
        self.assertEqual(len(commit), 40)
        self.assertIn("sets", document)

    def test_an_uncommitted_design_is_refused(self):
        self.make_repo()
        with self.assertRaises(vp.PreregError):
            vi.startup_guard(self.dir)

    def test_a_modified_design_is_refused(self):
        path = self.make_repo()
        self.commit_all()
        path.write_text(path.read_text().replace("20261212", "20261213"))
        with self.assertRaises(vp.PreregError):
            vi.startup_guard(self.dir)

    def test_a_model_hash_that_differs_is_refused(self):
        self.make_repo(recorded="0" * 64)
        self.commit_all()
        with self.assertRaises(vp.PreregError):
            vi.startup_guard(self.dir)

    def test_run_exits_before_any_request_when_the_guard_fails(self):
        self.make_repo()
        get = mock.Mock(side_effect=AssertionError("a request was made"))
        status = vi.main(["--run"], root=self.dir, get=get)
        self.assertEqual(status, 1)
        get.assert_not_called()
        self.assertFalse((self.dir / "data").exists())

    def test_hosts_other_than_the_preregistered_archives_and_penticton_are_refused(self):
        for url in (vi.weather_url("historical-forecast", "2024-03-10", [(4000, -10000)]),
                    vi.weather_url("era5", "2024-03-10", [(4000, -10000)]),
                    natural_inputs.AOD_URL + "?latitude=1", natural_inputs.FLUX_URL):
            vi.check_host(url)
        for url in ("https://example.com/x", "https://astr-zones.workers.dev/health",
                    "https://api.astr.app/zones", "http://archive-api.open-meteo.com/v1/archive",
                    "https://archive-api.open-meteo.com.evil.test/v1/archive",
                    "https://user@archive-api.open-meteo.com/v1/archive", "file:///etc/passwd"):
            with self.assertRaises(ValueError, msg=url):
                vi.check_host(url)

    def test_the_default_fetch_refuses_a_forbidden_host_before_touching_the_network(self):
        with self.assertRaises(ValueError):
            vi.fetch("https://astr-zones.workers.dev/health")

    def test_the_fetch_rejects_a_redirect_response_without_another_request(self):
        source = vi.FLUX_URL
        with mock.patch.object(vi.subprocess, "check_output", return_value=b"Moved\n302") as curl:
            with self.assertRaisesRegex(OSError, "HTTP 200"):
                vi.fetch(source)
            curl.assert_called_once_with([
                "curl", "--disable", "--fail", "--silent", "--show-error", "--proto", "=https",
                "--max-time", "35", "--write-out", "\n%{http_code}", "--url", source,
            ])

    def test_the_fetch_preserves_a_successful_binary_body(self):
        with mock.patch.object(vi.subprocess, "check_output", return_value=b"line\nline\n\n200"):
            self.assertEqual(vi.fetch(vi.FLUX_URL), b"line\nline\n")

    def test_aod_and_flux_parsers_are_the_phase_14_ones(self):
        self.assertIs(vi.load_aod, natural_inputs.load_aod)
        self.assertIs(vi.batch_groups, natural_inputs.batch_groups)
        self.assertIs(vi.parse_flux, natural_inputs.parse_flux)
        source = (HERE / "zone_ground" / "verdict_inputs.py").read_text()
        for name in ("def load_aod", "def parse_flux", "def hourly_values", "def batch_groups"):
            self.assertNotIn(name, source)

    def test_the_exclusion_order_is_the_preregistered_list(self):
        codes = [entry["code"] for entry in committed_document()["exclusions"]]
        self.assertEqual(list(vi.EXCLUSION_ORDER), codes)
        self.assertEqual(vi.first_code({"request-failed", "flux-missing"}), "flux-missing")
        self.assertEqual(vi.first_code({"duplicate", "aod-missing"}), "aod-missing")
        self.assertIsNone(vi.first_code(set()))
        with self.assertRaises(ValueError):
            vi.first_code({"made-up"})

    def test_spacing_between_network_requests_is_at_least_the_preregistered_gap(self):
        waits = []
        pacer = vi.Pacer(sleep=waits.append)
        pacer.after_request(units=1)
        pacer.after_request(units=16)
        self.assertTrue(all(wait >= vi.SPACING_SECONDS for wait in waits))
        self.assertGreater(waits[1], waits[0])


# -------------------------------------------------------------------------------------------- end to end


class FakeWorld:
    """A tiny synthetic world for one run: raw reports, a frozen set A, a release file and a fake API."""

    def __init__(self, base):
        self.base = Path(base)
        self.raw_dir = self.base / "raw"
        self.raw_dir.mkdir()
        self.calls = []
        self.fail_hosts = set()
        self.cells = {}

    def cell(self, lat, lon):
        return h3.latlng_to_cell(lat, lon, 8)

    def build(self):
        d = "2024-03-"
        rows = [
            # id, lat, lon, date, time, chart, cloud, elevation, note
            (1, 40.0, -100.0, d + "01", "06:00", "3", "clear", "100", "good"),
            (2, -30.0, 20.0, d + "02", "21:00", "4", "1/4 of sky", "200", "good south"),
            (3, 35.0, -90.0, d + "03", "06:00", "3", "clear", "50", "aod null"),
            (4, 36.0, -91.0, d + "04", "06:00", "3", "1/2 of sky", "60", "cloud null"),
            (5, 37.0, -92.0, d + "05", "06:00", "3", "clear", "", "elevation blank"),
            (6, 45.0, 10.0, d + "06", "21:00", "5", "clear", "300", "forecast request fails"),
            (7, 41.0, -101.0, d + "07", "06:00", "0", "clear", "10", "chart 0"),
            (8, 78.0, 10.0, "2024-01-08", "23:00", "3", "clear", "10", "outside coverage"),
            (9, 42.0, -102.0, d + "09", "18:00", "3", "clear", "10", "sun up"),
            (10, 43.0, -103.0, d + "10", "06:00", "6", "over 1/2 of sky", "10", "era5 null"),
            (11, 44.0, -104.0, "2023-01-05", "06:00", "3", "clear", "10", "flux missing"),
            (12, 40.0, -100.0, d + "01", "06:00", "3", "clear", "100", "duplicate of 1"),
        ]
        header = "ID,ObsType,Latitude,Longitude,Elevation(m),LocalDate,LocalTime,UTDate,UTTime,LimitingMag," \
                 "SQMReading,SQMSerial,CloudCover,Constellation,SkyComment,LocationComment,Country\n"
        lines = [header]
        for ident, lat, lon, date, time, chart, cloud, elevation, _ in rows:
            lines.append(f"{ident},GAN,{lat},{lon},{elevation},{date},{time},{date},{time},{chart},,,{cloud},X,,,Y\n")
        (self.raw_dir / "GaN2024.csv").write_text("".join(lines))
        self.rows = rows
        for ident, lat, lon, date, time, *_ in rows:
            self.cells[ident] = self.cell(lat, lon)

        # Set A: four frozen rows, joined to raw rows 101 to 104 added below.
        extra = [
            (101, 50.0, 8.0, d + "11", "23:00", "3", "clear", "120", ""),
            (102, 51.0, 9.0, d + "12", "23:00", "3", "clear", "130", ""),
            (103, 52.0, 10.0, d + "13", "23:00", "0", "clear", "140", ""),
            (104, 53.0, 11.0, d + "14", "23:00", "3", "clear", "", ""),
        ]
        with (self.raw_dir / "GaN2024.csv").open("a") as stream:
            for ident, lat, lon, date, time, chart, cloud, elevation, _ in extra:
                stream.write(f"{ident},GAN,{lat},{lon},{elevation},{date},{time},{date},{time},{chart},19.5,,{cloud},X,,,Y\n")
        self.extra = extra
        self.ground_csv = self.base / "ground-readings.csv"
        self.ground_inputs = self.base / "ground-inputs.csv"
        columns = ["source", "readingId", "utc", "lat", "lon", "sqm", "instrument", "cloudField", "limitingMag",
                   "sunAlt", "moonAlt", "h3", "insideVnlCoverage"]
        with self.ground_csv.open("w", newline="") as stream:
            writer = csv.writer(stream, lineterminator="\n")
            writer.writerow(columns)
            for ident, lat, lon, date, time, chart, *_ in extra:
                writer.writerow(["globe-at-night-sqm", f"globe-at-night-sqm:2024:{ident}", f"{date}T{time}:00Z", lat,
                                 lon, 19.5, "SQM", "clear", chart, -40.0, -30.0, self.cell(lat, lon), True])
        with self.ground_inputs.open("w", newline="") as stream:
            writer = csv.writer(stream, lineterminator="\n")
            writer.writerow(["readingId", "f107", "galacticB", "aod550", "aodSource"])
            writer.writerow(["globe-at-night-sqm:2024:101", 150.0, 10.0, 0.08, "cams_global"])
            writer.writerow(["globe-at-night-sqm:2024:102", 150.0, 11.0, "", "missing"])
            writer.writerow(["globe-at-night-sqm:2024:103", 150.0, 12.0, 0.1, "cams_global"])
            writer.writerow(["globe-at-night-sqm:2024:104", 150.0, 13.0, 0.1, "cams_global"])
        stored = [self.cells[i] for i in (1, 2, 3, 4, 5, 6, 10, 11, 12)] + [self.cell(50.0, 8.0), self.cell(51.0, 9.0)]
        write_zones(self.base / "zones.bin", [(int(c, 16), 1 + i % 9, 1.0, 0.4 * (i + 1)) for i, c in
                                              enumerate(sorted(set(stored)))])
        self.flux_text = self.flux_table()

    def flux_table(self):
        lines = ["fluxdate fluxtime fluxjulian fluxcarrington fluxobsflux fluxadjflux fluxursi\n"]
        day = dt.date(2023, 1, 1)
        while day <= dt.date(2025, 12, 31):
            lines.append(f"{day:%Y%m%d} 200000 2460000.0 2000.0 {120 + day.toordinal() % 7}.0 120.0 100.0\n")
            day += dt.timedelta(days=1)
        return "".join(lines)

    def get(self, url):
        self.calls.append(url)
        parsed = urlparse(url)
        if parsed.hostname == "www.spaceweather.gc.ca":
            return self.flux_text.encode()
        query = parse_qs(parsed.query)
        day = query["start_date"][0]
        lats = [float(v) for v in query["latitude"][0].split(",")]
        lons = [float(v) for v in query["longitude"][0].split(",")]
        host = parsed.hostname
        if host in self.fail_hosts:
            raise OSError("simulated outage")
        blocks = []
        for lat, lon in zip(lats, lons):
            values = [40.0] * 24
            if host == "historical-forecast-api.open-meteo.com":
                if day == "2024-03-06" and abs(lat - 45.0) < 0.5:
                    raise OSError("simulated outage")
                if day == "2024-03-04" and abs(lat - 36.0) < 0.5:
                    values = [None] * 24
            if host == "archive-api.open-meteo.com" and day == "2024-03-10" and abs(lat - 43.0) < 0.5:
                values = [None] * 24
            block = {"latitude": lat, "longitude": lon, "utc_offset_seconds": 0, "timezone": "GMT", "elevation": 88.0,
                     "hourly": {"time": [f"{day}T{h:02d}:00" for h in range(24)]}}
            if host == "air-quality-api.open-meteo.com":
                aod = [None] * 24 if day == "2024-03-03" and abs(lat - 35.0) < 0.5 else [0.1] * 24
                block["hourly"]["aerosol_optical_depth"] = aod
            else:
                block["hourly"]["cloud_cover"] = values
            blocks.append(block)
        return json.dumps(blocks if len(blocks) > 1 else blocks[0]).encode()

    def paths(self):
        return vi.Paths(raw_dir=self.raw_dir, ground_csv=self.ground_csv, ground_inputs=self.ground_inputs,
                        zones_bin=self.base / "zones.bin", cache_dir=self.base / "cache", out_dir=self.base / "out")


class EndToEndTests(OfflineCase):
    def setUp(self):
        super().setUp()
        self.world = FakeWorld(self.dir)
        self.world.build()
        self.doc = committed_document()
        self.waits = []
        self.summary = vi.run(self.doc, self.world.paths(), commit="a" * 40, get=self.world.get,
                              sleep=self.waits.append)
        self.out = self.world.paths().out_dir
        with (self.out / "verdict-inputs.csv").open(newline="") as stream:
            self.rows = list(csv.DictReader(stream))
        self.receipts = json.loads((self.out / "acquisition-receipts.json").read_text())
        self.exclusions = json.loads((self.out / "exclusions-acquisition.json").read_text())

    def kept(self, set_label):
        return {row["readingId"].rsplit(":", 1)[1]: row for row in self.rows if row["set"] == set_label}

    def excluded(self, set_label, code):
        return sorted(entry.rsplit(":", 1)[1] for entry in self.exclusions[f"set{set_label}"]["ids"].get(code, []))

    def test_every_kept_row_carries_every_input_and_nothing_is_defaulted(self):
        self.assertTrue(self.rows)
        for row in self.rows:
            for column in ("aod550", "f30", "zoneR", "moonIllumination", "elevation", "sunAlt", "moonAlt", "utc"):
                self.assertTrue(row[column], (row["set"], row["readingId"], column))
            self.assertEqual(row["excludedReason"], "")
            if row["set"] == "B":
                self.assertTrue(row["cloudForecast"], row["readingId"])
            else:
                self.assertEqual(row["cloudForecast"], "")

    def test_each_reason_excludes_exactly_the_report_that_has_it(self):
        self.assertEqual(self.excluded("B", "aod-missing"), ["3"])
        self.assertEqual(self.excluded("B", "weather-hour-missing"), ["4"])
        self.assertEqual(self.excluded("B", "elevation-missing"), ["104", "5"])
        self.assertEqual(self.excluded("B", "request-failed"), ["6"])
        self.assertEqual(self.excluded("B", "flux-missing"), ["11"])
        self.assertEqual(self.excluded("A", "aod-missing"), ["102"])
        self.assertEqual(self.excluded("A", "chart-missing"), ["103"])
        self.assertEqual(self.excluded("A", "elevation-missing"), ["104"])
        self.assertEqual(sorted(self.kept("A")), ["101"])
        self.assertNotIn("3", self.kept("B"))
        self.assertIn("1", self.kept("B"))
        self.assertIn("2", self.kept("B"))

    def test_population_exclusions_and_filters_are_counted(self):
        pre = self.exclusions["setB"]["preSelection"]
        self.assertEqual(pre["duplicate"], 1)
        self.assertEqual(pre["outside-coverage"], 1)
        filtered = self.exclusions["setB"]["filteredOut"]
        self.assertGreaterEqual(filtered["chart"], 2)
        self.assertEqual(filtered["sun"], 1)

    def test_kept_plus_excluded_reconciles_to_the_report_count_of_each_set(self):
        a, b = self.exclusions["setA"], self.exclusions["setB"]
        self.assertEqual(a["reports"], 4)
        self.assertEqual(a["kept"] + a["excluded"], a["reports"])
        self.assertEqual(a["kept"], len(self.kept("A")))
        self.assertEqual(b["kept"] + b["excluded"], b["selected"])
        self.assertEqual(b["kept"], len(self.kept("B")))
        self.assertEqual(sum(a["byReason"].values()), a["excluded"])
        self.assertEqual(sum(b["byReason"].values()), b["excluded"])
        self.assertEqual(b["passedFilters"], b["preSelection"]["duplicate"] + b["preSelection"]["outside-coverage"]
                         + b["preSelection"]["no-zone"] + b["stratified"])
        self.assertEqual(self.exclusions["sensitivity"]["era5Missing"], 1)
        self.assertEqual(self.kept("B")["10"]["cloudEra5"], "")
        self.assertEqual(self.kept("B")["1"]["cloudEra5"], "40.0")

    def test_the_receipts_state_counts_against_the_caps_and_the_hosts(self):
        requests = self.receipts["requests"]
        self.assertLessEqual(requests["total"], 4500)
        self.assertTrue(all(units <= 1500 for units in requests["byApi"].values()))
        self.assertEqual(requests["total"], sum(requests["byApi"].values()))
        self.assertEqual(self.receipts["caps"], {"perApiLocationUnits": 1500, "totalLocationUnits": 4500})
        hosts = {urlparse(url).hostname for url in self.world.calls}
        self.assertEqual(hosts, {"historical-forecast-api.open-meteo.com", "archive-api.open-meteo.com",
                                 "air-quality-api.open-meteo.com", "www.spaceweather.gc.ca"})
        self.assertEqual(sorted(self.receipts["hosts"]), sorted(hosts))
        self.assertEqual(self.receipts["preregistrationCommit"], "a" * 40)
        self.assertEqual(self.receipts["setB"]["targetUsed"], 40)
        self.assertFalse(self.receipts["setB"]["capBound"])
        self.assertTrue(self.receipts["failedRequests"])
        self.assertIn("archived forecast, not actual weather", json.dumps(self.receipts))

    def test_a_failed_request_is_retried_at_most_once(self):
        failing = [url for url in self.world.calls if "historical-forecast" in url and "2024-03-06" in url]
        self.assertEqual(len(failing), 2)
        self.assertTrue(all(wait >= vi.SPACING_SECONDS for wait in self.waits))

    def test_failed_batches_are_retried_only_after_the_whole_first_pass(self):
        days = [parse_qs(urlparse(url).query)["start_date"][0] for url in self.world.calls
                if "historical-forecast" in url]
        first, second = [index for index, day in enumerate(days) if day == "2024-03-06"]
        self.assertTrue(any(day > "2024-03-06" for day in days[first + 1:second]),
                        "the retry must come after later batches were tried once")

    def test_a_second_run_is_refused_and_makes_no_request(self):
        published = {name: (self.out / name).read_bytes() for name in vi.OUTPUT_NAMES}
        calls = len(self.world.calls)
        with self.assertRaises(vi.RunError):
            vi.run(self.doc, self.world.paths(), commit="a" * 40, get=self.world.get, sleep=lambda s: None)
        self.assertEqual(len(self.world.calls), calls)
        self.assertEqual({name: (self.out / name).read_bytes() for name in vi.OUTPUT_NAMES}, published)

    def test_an_interruption_at_publication_leaves_every_output_unreadable_and_can_be_retried(self):
        with tempfile.TemporaryDirectory() as other:
            out_dir = Path(other)
            output_bytes = {name: (self.out / name).read_bytes() for name in vi.OUTPUT_NAMES}

            def interrupted(staged, destination):
                self.assertEqual(vi.check_outputs(staged), [])
                self.assertEqual(destination, out_dir / vi.ACQUISITION_DIR)
                self.assertTrue(all((out_dir / name).is_symlink() for name in vi.OUTPUT_NAMES))
                self.assertFalse(any((out_dir / name).is_file() for name in vi.OUTPUT_NAMES))
                raise OSError("simulated interruption before the publish rename")

            with mock.patch.object(Path, "rename", autospec=True, side_effect=interrupted):
                with self.assertRaisesRegex(OSError, "simulated interruption"):
                    vi._publish_acquisition(out_dir, output_bytes)
            self.assertFalse(any((out_dir / name).is_file() for name in vi.OUTPUT_NAMES))
            self.assertEqual(list(out_dir.glob(".acquisition-staging-*")), [])

            vi._publish_acquisition(out_dir, output_bytes)
            self.assertEqual(vi.check_outputs(out_dir), [])
            self.assertEqual({name: (out_dir / name).read_bytes() for name in vi.OUTPUT_NAMES}, output_bytes)

    def test_inconsistent_staged_outputs_are_never_published(self):
        with tempfile.TemporaryDirectory() as other:
            out_dir = Path(other)
            output_bytes = {name: (self.out / name).read_bytes() for name in vi.OUTPUT_NAMES}
            output_bytes["verdict-inputs.csv"] += b"\n"
            with self.assertRaisesRegex(vi.RunError, "failed validation"):
                vi._publish_acquisition(out_dir, output_bytes)
            self.assertEqual(list(out_dir.iterdir()), [])

    def test_legacy_regular_outputs_stay_readable_and_are_never_replaced(self):
        with tempfile.TemporaryDirectory() as other:
            out_dir = Path(other)
            output_bytes = {name: (self.out / name).read_bytes() for name in vi.OUTPUT_NAMES}
            for name, content in output_bytes.items():
                (out_dir / name).write_bytes(content)
            self.assertEqual(vi.check_outputs(out_dir), [])
            before = len(self.world.calls)
            with self.assertRaisesRegex(vi.RunError, "legacy acquisition evidence"):
                vi.run(self.doc, self.world.paths()._replace(out_dir=out_dir), commit="a" * 40,
                       get=self.world.get, sleep=self.waits.append)
            self.assertEqual(len(self.world.calls), before)
            self.assertEqual({name: (out_dir / name).read_bytes() for name in vi.OUTPUT_NAMES}, output_bytes)

    def test_check_accepts_the_outputs_and_names_a_tampered_one(self):
        self.assertEqual(vi.check_outputs(self.out, self.world.paths().cache_dir), [])
        csv_path = self.out / "verdict-inputs.csv"
        original = csv_path.read_text()
        csv_path.write_text(original + "\n")
        self.assertTrue(vi.check_outputs(self.out, self.world.paths().cache_dir))
        csv_path.write_text(original)
        self.assertEqual(vi.check_outputs(self.out, self.world.paths().cache_dir), [])
        receipts_path = self.out / "acquisition-receipts.json"
        broken = copy.deepcopy(self.receipts)
        broken["requests"]["total"] = 4501
        receipts_path.write_text(json.dumps(broken))
        self.assertTrue(any("4500" in problem or "cap" in problem for problem in
                            vi.check_outputs(self.out, self.world.paths().cache_dir)))

    def test_a_cap_that_binds_mid_run_excludes_the_rest_as_request_failed_and_never_exceeds(self):
        with tempfile.TemporaryDirectory() as other:
            world = FakeWorld(other)
            world.build()
            counter = vi.RequestCounter(per_api=3, total=9)
            vi.run(self.doc, world.paths(), commit="b" * 40, get=world.get, sleep=lambda s: None, counter=counter)
            self.assertLessEqual(counter.total, 9)
            self.assertTrue(all(units <= 3 for units in counter.units.values()))
            receipts = json.loads((world.paths().out_dir / "acquisition-receipts.json").read_text())
            self.assertTrue(receipts["capBound"])
            exclusions = json.loads((world.paths().out_dir / "exclusions-acquisition.json").read_text())
            self.assertGreater(exclusions["setB"]["byReason"]["request-failed"], 0)


class CircuitBreakerTests(OfflineCase):
    def world(self, *hosts):
        world = FakeWorld(self.dir)
        world.build()
        world.fail_hosts = set(hosts)
        return world

    def hosts_called(self, world, host):
        return [url for url in world.calls if urlparse(url).hostname == host]

    def test_a_primary_api_that_fails_from_the_start_aborts_the_run_and_writes_nothing(self):
        world = self.world("historical-forecast-api.open-meteo.com")
        with self.assertRaises(vi.RunError):
            vi.run(committed_document(), world.paths(), commit="c" * 40, get=world.get, sleep=lambda s: None)
        self.assertEqual(len(self.hosts_called(world, "historical-forecast-api.open-meteo.com")), vi.BREAKER_FAILURES)
        self.assertEqual(self.hosts_called(world, "air-quality-api.open-meteo.com"), [])
        self.assertEqual(self.hosts_called(world, "archive-api.open-meteo.com"), [])
        self.assertEqual(list(world.paths().out_dir.iterdir()), [])

    def test_the_sensitivity_api_failing_from_the_start_is_dropped_not_fatal(self):
        world = self.world("archive-api.open-meteo.com")
        vi.run(committed_document(), world.paths(), commit="c" * 40, get=world.get, sleep=lambda s: None)
        out = world.paths().out_dir
        receipts = json.loads((out / "acquisition-receipts.json").read_text())
        exclusions = json.loads((out / "exclusions-acquisition.json").read_text())
        with (out / "verdict-inputs.csv").open(newline="") as stream:
            rows = [row for row in csv.DictReader(stream) if row["set"] == "B"]
        self.assertEqual(receipts["abortedApis"], ["era5"])
        self.assertEqual(len(self.hosts_called(world, "archive-api.open-meteo.com")), vi.BREAKER_FAILURES)
        self.assertTrue(rows)
        self.assertTrue(all(row["cloudEra5"] == "" and row["cloudForecast"] for row in rows))
        self.assertEqual(exclusions["sensitivity"]["era5Missing"], len(rows))
        self.assertEqual(vi.check_outputs(out, world.paths().cache_dir), [])


if __name__ == "__main__":
    unittest.main()
