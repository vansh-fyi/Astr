"""Offline tests of the release-time predicted solar-cycle table builder
(scripts/build_solar_cycle_table.py, decision D-22).

Every fixture is synthetic and shaped like NOAA SWPC's predicted-solar-cycle.json as recorded in
the phase research: a list of objects with a "time-tag" month key and a "predicted_f10.7" central
value (plus band keys the builder ignores). No test makes a network call; the fetch function takes
an injected get and the tests pass a fake.
"""

import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))

import build_solar_cycle_table as builder
from datetime import date

RELEASE = date(2026, 12, 12)


def month_keys(first, count):
    """Return count consecutive 'YYYY-MM' keys from first (a (year, month) pair)."""
    year, month = first
    keys = []
    for _ in range(count):
        keys.append(f"{year:04d}-{month:02d}")
        month += 1
        if month == 13:
            year, month = year + 1, 1
    return keys


def predicted_rows(first=(2026, 6), count=55, value=100.0):
    return [{"time-tag": key, "predicted_f10.7": value + index * .1234567, "high_f10.7": value + 20,
             "low_f10.7": value - 20} for index, key in enumerate(month_keys(first, count))]


def raw(rows):
    return json.dumps(rows).encode()


class BuildTableTest(unittest.TestCase):
    def test_builds_a_table_ending_2030_12_for_the_2026_12_12_release(self):
        data = raw(predicted_rows())
        table = builder.build_table(data, RELEASE)
        self.assertEqual(table["issued"], "2026-12-12")
        self.assertEqual(table["sourceUrl"], builder.SOURCE_URL)
        self.assertEqual(table["sourceSha256"], hashlib.sha256(data).hexdigest())
        months = table["months"]
        self.assertEqual(len(months), 55)
        self.assertEqual(months[0]["month"], "2026-06")
        self.assertEqual(months[-1]["month"], "2030-12")
        self.assertEqual([row["month"] for row in months], sorted(row["month"] for row in months))

    def test_values_are_rounded_to_three_decimals(self):
        table = builder.build_table(raw(predicted_rows()), RELEASE)
        self.assertEqual(table["months"][1]["f107"], 100.123)
        for row in table["months"]:
            self.assertEqual(row["f107"], round(row["f107"], 3))

    def test_accepts_a_last_month_exactly_12_months_after_the_release(self):
        rows = predicted_rows(first=(2026, 6), count=19)  # 2026-06 to 2027-12
        table = builder.build_table(raw(rows), RELEASE)
        self.assertEqual(table["months"][-1]["month"], "2027-12")

    def test_refuses_a_last_month_11_months_after_the_release(self):
        rows = predicted_rows(first=(2026, 6), count=18)  # ends 2027-11
        with self.assertRaisesRegex(builder.TableError, "12 months"):
            builder.build_table(raw(rows), RELEASE)

    def test_refuses_a_table_that_ends_before_the_release(self):
        rows = predicted_rows(first=(2024, 1), count=12)
        with self.assertRaisesRegex(builder.TableError, "12 months"):
            builder.build_table(raw(rows), RELEASE)

    def test_refuses_empty_and_non_list_input(self):
        for body in (b"[]", b"{}", b"null", b"not json", b'"text"'):
            with self.subTest(body=body):
                with self.assertRaises(builder.TableError):
                    builder.build_table(body, RELEASE)

    def test_refuses_a_row_with_a_missing_predicted_value(self):
        rows = predicted_rows()
        del rows[7]["predicted_f10.7"]
        with self.assertRaises(builder.TableError):
            builder.build_table(raw(rows), RELEASE)

    def test_refuses_non_finite_and_non_numeric_values(self):
        for bad in ("NaN", "Infinity", "-Infinity", None, "100", True, [], {}):
            with self.subTest(bad=bad):
                rows = predicted_rows()
                rows[3]["predicted_f10.7"] = bad
                body = json.dumps(rows).replace('"NaN"', "NaN").replace('"Infinity"', "Infinity").replace(
                    '"-Infinity"', "-Infinity").encode()
                with self.assertRaises(builder.TableError):
                    builder.build_table(body, RELEASE)

    def test_refuses_values_below_50_and_above_400(self):
        for bad in (49.999, 0, -5, 400.001, 1000):
            with self.subTest(bad=bad):
                rows = predicted_rows()
                rows[10]["predicted_f10.7"] = bad
                with self.assertRaisesRegex(builder.TableError, "outside"):
                    builder.build_table(raw(rows), RELEASE)

    def test_accepts_the_range_bounds(self):
        rows = predicted_rows()
        rows[0]["predicted_f10.7"] = 50
        rows[1]["predicted_f10.7"] = 400
        table = builder.build_table(raw(rows), RELEASE)
        self.assertEqual((table["months"][0]["f107"], table["months"][1]["f107"]), (50, 400))

    def test_refuses_a_repeated_month(self):
        rows = predicted_rows()
        rows[5]["time-tag"] = rows[4]["time-tag"]
        with self.assertRaisesRegex(builder.TableError, "ascending"):
            builder.build_table(raw(rows), RELEASE)

    def test_refuses_a_decreasing_month(self):
        rows = predicted_rows()
        rows[5], rows[6] = rows[6], rows[5]
        with self.assertRaisesRegex(builder.TableError, "ascending"):
            builder.build_table(raw(rows), RELEASE)

    def test_refuses_malformed_month_strings(self):
        for bad in ("2026-6", "2026-13", "2026-00", "26-06", "2026/06", "2026-06-01", " 2026-06", "", None, 202606):
            with self.subTest(bad=bad):
                rows = predicted_rows()
                rows[0]["time-tag"] = bad
                with self.assertRaises(builder.TableError):
                    builder.build_table(raw(rows), RELEASE)

    def test_refuses_a_file_whose_month_key_differs(self):
        rows = [{"time_tag": row["time-tag"], "predicted_f10.7": row["predicted_f10.7"]}
                for row in predicted_rows()]
        with self.assertRaisesRegex(builder.TableError, "time-tag"):
            builder.build_table(raw(rows), RELEASE)

    def test_refuses_a_file_whose_value_key_differs(self):
        rows = [{"time-tag": row["time-tag"], "predicted_f107": row["predicted_f10.7"]}
                for row in predicted_rows()]
        with self.assertRaisesRegex(builder.TableError, "predicted_f10.7"):
            builder.build_table(raw(rows), RELEASE)

    def test_refuses_a_row_that_is_not_an_object(self):
        rows = predicted_rows()
        rows[2] = [1, 2, 3]
        with self.assertRaises(builder.TableError):
            builder.build_table(raw(rows), RELEASE)


class RenderAndWriteTest(unittest.TestCase):
    def test_same_input_gives_byte_identical_output(self):
        data = raw(predicted_rows())
        first = builder.render(builder.build_table(data, RELEASE))
        second = builder.render(builder.build_table(data, RELEASE))
        self.assertEqual(first, second)

    def test_output_has_sorted_keys_and_one_trailing_newline(self):
        text = builder.render(builder.build_table(raw(predicted_rows()), RELEASE))
        self.assertTrue(text.endswith("}\n"))
        self.assertFalse(text.endswith("\n\n"))
        parsed = json.loads(text)
        self.assertEqual(list(parsed), sorted(parsed))
        self.assertEqual(list(parsed), ["issued", "months", "sourceSha256", "sourceUrl"])
        for row in parsed["months"]:
            self.assertEqual(list(row), ["f107", "month"])

    def test_a_refused_build_writes_nothing(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "predicted.json"
            output = Path(directory) / "out" / "table.json"
            source.write_bytes(raw(predicted_rows(first=(2026, 6), count=18)))
            code = builder.main(["--input", str(source), "--release-date", "2026-12-12",
                                 "--output", str(output)])
            self.assertNotEqual(code, 0)
            self.assertFalse(output.exists())
            self.assertEqual(list(Path(directory).glob("out/*")), [])

    def test_main_writes_the_table_from_a_saved_file(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "predicted.json"
            output = Path(directory) / "table.json"
            data = raw(predicted_rows())
            source.write_bytes(data)
            code = builder.main(["--input", str(source), "--release-date", "2026-12-12",
                                 "--output", str(output)])
            self.assertEqual(code, 0)
            parsed = json.loads(output.read_text())
            self.assertEqual(parsed["sourceSha256"], hashlib.sha256(data).hexdigest())
            self.assertEqual(parsed["issued"], "2026-12-12")

    def test_main_rejects_a_bad_release_date(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "predicted.json"
            source.write_bytes(raw(predicted_rows()))
            with self.assertRaises(SystemExit):
                builder.main(["--input", str(source), "--release-date", "12/12/2026",
                              "--output", str(Path(directory) / "t.json")])


class FetchTest(unittest.TestCase):
    def test_fetch_uses_the_injected_get_once_and_returns_its_bytes(self):
        calls = []

        def fake_get(url):
            calls.append(url)
            return b"[]"

        self.assertEqual(builder.fetch(builder.SOURCE_URL, get=fake_get), b"[]")
        self.assertEqual(calls, [builder.SOURCE_URL])

    def test_fetch_refuses_a_host_other_than_noaa(self):
        with self.assertRaises(builder.TableError):
            builder.fetch("https://example.com/predicted-solar-cycle.json", get=lambda url: b"[]")

    def test_main_fetches_through_the_injected_get_when_there_is_no_input(self):
        calls = []
        data = raw(predicted_rows())

        def fake_get(url):
            calls.append(url)
            return data

        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "table.json"
            code = builder.main(["--release-date", "2026-12-12", "--output", str(output)], get=fake_get)
            self.assertEqual(code, 0)
            self.assertEqual(calls, [builder.SOURCE_URL])
            self.assertTrue(output.exists())


class CheckAssetTest(unittest.TestCase):
    def write_table(self, directory, rows=None, mutate=None):
        table = builder.build_table(raw(rows or predicted_rows()), RELEASE)
        if mutate:
            mutate(table)
        path = Path(directory) / "table.json"
        path.write_text(builder.render(table))
        return path

    def test_check_passes_for_a_fresh_table(self):
        with tempfile.TemporaryDirectory() as directory:
            path = self.write_table(directory)
            self.assertEqual(builder.check_asset(path, today=date(2026, 12, 12)), [])

    def test_check_fails_when_the_table_no_longer_reaches_12_months_past_today(self):
        with tempfile.TemporaryDirectory() as directory:
            path = self.write_table(directory)
            problems = builder.check_asset(path, today=date(2030, 1, 1))
            self.assertTrue(any("12 months" in problem for problem in problems))

    def test_check_reports_schema_errors(self):
        def drop_hash(table):
            del table["sourceSha256"]

        def swap_months(table):
            table["months"][4], table["months"][5] = table["months"][5], table["months"][4]

        def bad_value(table):
            table["months"][2]["f107"] = 9999

        for mutate in (drop_hash, swap_months, bad_value):
            with self.subTest(mutate=mutate.__name__):
                with tempfile.TemporaryDirectory() as directory:
                    path = self.write_table(directory, mutate=mutate)
                    self.assertNotEqual(builder.check_asset(path, today=date(2026, 12, 12)), [])

    def test_check_reports_a_missing_or_unparseable_file(self):
        with tempfile.TemporaryDirectory() as directory:
            self.assertNotEqual(builder.check_asset(Path(directory) / "none.json", today=date(2026, 12, 12)), [])
            bad = Path(directory) / "bad.json"
            bad.write_text("{")
            self.assertNotEqual(builder.check_asset(bad, today=date(2026, 12, 12)), [])

    def test_check_flags_a_file_that_is_not_in_the_canonical_rendering(self):
        with tempfile.TemporaryDirectory() as directory:
            path = self.write_table(directory)
            path.write_text(path.read_text().rstrip("\n"))
            self.assertTrue(any("canonical" in problem for problem in builder.check_asset(
                path, today=date(2026, 12, 12))))


if __name__ == "__main__":
    unittest.main()
