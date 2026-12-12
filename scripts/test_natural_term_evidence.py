#!/usr/bin/env python3
"""Checks scripts/natural_term_evidence.py (plan 14.1-02).

The decision rule below is committed BEFORE the evidence is computed: the module
constants are fixed first, and the tests then require the script and its output
files to follow them. Nothing here reads a number out of the evidence to decide
what the rule is.

Run: python3 scripts/test_natural_term_evidence.py
"""

import importlib
import json
import math
import sys
import unittest
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
DATA = ROOT / "docs" / "data" / "natural"
sys.path.insert(0, str(HERE))

# --- The rule, fixed first (D-21, RESEARCH R1) --------------------------------------------------

# Phase 14's measured between-night scatter of treated SQM readings is 0.1304 mag
# (docs/data/zones/preregistration.json targets.measuredScatter); the resolution is that
# number to two decimals.
RESOLUTION_MAG = 0.13

R1_TEXT = (
    "Adopt a term when (a) a peer-reviewed reference gives its form and size, "
    "(b) the 90th percentile of its absolute SQM deviation over the app's domain "
    "(latitude -70 to 70, every astronomically dark hour, 2026 to 2030, measured from "
    "the model's own reference mean) is at least 0.13 mag, and "
    "(c) it can be held to shared vectors in three languages. "
    "Otherwise document it and leave it out (D-21)."
)

DOMAIN = {
    "dayStep": 5,
    "end": "2030-12-12",
    "latMax": 70,
    "latMin": -70,
    "latStep": 10,
    "lonMax": 150,
    "lonMin": -180,
    "lonStep": 30,
    "start": "2026-12-12",
    "sunAltitudeMaxDeg": -18,
}

ENSEMBLE = {
    "dayStep": 5,
    "end": "2027-12-12",
    "fluxSfu": 129,
    "latMax": 65,
    "latMin": -65,
    "latStep": 10,
    "lonMax": 150,
    "lonMin": -180,
    "lonStep": 30,
    "start": "2026-12-12",
    "sunAltitudeMaxDeg": -18,
    "weight": "cos(latitude)",
}

DROP_NO_TABLE = "no lawful table (D-21)"
AURORA_LIMIT_TEXT = (
    "At geomagnetic latitudes where aurora is possible the natural sky can be brighter "
    "than modelled during auroral activity; this is not modelled."
)
TERMS = (
    "airglowSolarCycle", "zodiacal", "starlight", "airglowSeasonal", "airglowLatitude",
    "airglowNightDecay", "airglowShortTerm", "auroraBrightening", "aodDependenceDiffuse",
)
# A reduced sampling keeps the synthetic-table tests fast; the committed domain is DOMAIN.
FAST = {"dayStep": 60, "latStep": 35, "lonStep": 60}


def load():
    return importlib.import_module("natural_term_evidence")


def synthetic_table(low, high):
    """Brightness falling by high/low from the ecliptic (|beta| 0) to its pole (|beta| 90).

    The zenith spans the whole range of ecliptic latitude over the dark hours of the domain, so a
    table that varies with latitude varies across the sampled sky (a table that varies only with
    helioecliptic longitude barely does, because dark zeniths are mostly far from the Sun).
    """
    xs = [0.0, 45.0, 90.0, 135.0, 180.0]
    ys = [0.0, 30.0, 60.0, 90.0]
    return {
        "axes": {"x": xs, "y": ys},
        "unit": "S10(V)",
        "values": [[high * (low / high) ** (y / 90.0) for _ in xs] for y in ys],
    }


class RuleIsCommittedFirst(unittest.TestCase):
    def setUp(self):
        self.nte = load()

    def test_resolution_is_the_measured_scatter_to_two_decimals(self):
        scatter = json.loads((ROOT / "docs/data/zones/preregistration.json").read_text())["targets"]["measuredScatter"]
        self.assertEqual(RESOLUTION_MAG, round(scatter, 2))
        self.assertEqual(self.nte.RESOLUTION_MAG, RESOLUTION_MAG)

    def test_script_and_files_carry_the_same_rule_and_domain(self):
        self.assertEqual(self.nte.R1_TEXT, R1_TEXT)
        decisions = json.loads((DATA / "natural-term-decisions.json").read_text())
        evidence = json.loads((DATA / "natural-term-evidence.json").read_text())
        self.assertEqual(decisions["rule"], R1_TEXT)
        self.assertEqual(decisions["resolutionMag"], RESOLUTION_MAG)
        self.assertEqual(evidence["domain"], DOMAIN)
        self.assertEqual(evidence["ensemble"]["definition"], ENSEMBLE)


class ClosedFormGeometry(unittest.TestCase):
    def setUp(self):
        self.nte = load()

    def test_j2000_epoch_and_sidereal_time(self):
        days = self.nte.days_since_j2000(datetime(2000, 1, 1, 12, tzinfo=timezone.utc).timestamp())
        self.assertAlmostEqual(days, 0.0, places=9)
        self.assertAlmostEqual(self.nte.gmst_deg(days), 280.46061837, places=7)

    def test_transforms_hit_known_directions(self):
        nte = self.nte
        l, b = nte.equatorial_to_galactic(266.40499, -28.93617)
        self.assertLess(min(l, 360 - l), 0.01)
        self.assertAlmostEqual(b, 0.0, delta=0.01)
        self.assertAlmostEqual(nte.equatorial_to_galactic(192.85948, 27.12825)[1], 90.0, delta=1e-6)
        l, b = nte.equatorial_to_galactic(0.0, 0.0)
        self.assertAlmostEqual(l, 96.337, delta=0.01)
        self.assertAlmostEqual(b, -60.189, delta=0.01)
        self.assertAlmostEqual(nte.equatorial_to_ecliptic(270.0, 90.0 - 23.4392911)[1], 90.0, delta=1e-6)
        lam, beta = nte.equatorial_to_ecliptic(0.0, 0.0)
        self.assertAlmostEqual(min(lam, 360 - lam), 0.0, places=9)
        self.assertAlmostEqual(beta, 0.0, places=9)

    def test_sun_longitude_and_altitude(self):
        nte = self.nte
        equinox = nte.days_since_j2000(datetime(2027, 3, 20, 20, 25, tzinfo=timezone.utc).timestamp())
        lam = nte.sun_ecliptic_longitude(equinox)
        self.assertLess(min(lam, 360 - lam), 0.1)
        noon = nte.days_since_j2000(datetime(2027, 3, 20, 12, 7, tzinfo=timezone.utc).timestamp())
        self.assertGreater(nte.sun_altitude(noon, 0.0, 0.0), 85.0)
        self.assertLess(nte.sun_altitude(noon, 0.0, 180.0), -85.0)


class BilinearInterpolationInLogBrightness(unittest.TestCase):
    def setUp(self):
        self.nte = load()

    def test_flat_table_returns_its_value_and_midpoint_is_geometric(self):
        flat = {"axes": {"x": [0.0, 180.0], "y": [0.0, 90.0]}, "values": [[50.0, 50.0], [50.0, 50.0]]}
        self.assertAlmostEqual(self.nte.bilinear_log(flat, 33.0, 71.0), 50.0, places=9)
        steep = {"axes": {"x": [0.0, 180.0], "y": [0.0, 90.0]}, "values": [[1.0, 100.0], [1.0, 100.0]]}
        self.assertAlmostEqual(self.nte.bilinear_log(steep, 90.0, 45.0), 10.0, places=9)
        self.assertAlmostEqual(self.nte.bilinear_log(steep, 500.0, 45.0), 100.0, places=9)


class TermEvidenceFollowsTheRule(unittest.TestCase):
    def setUp(self):
        self.nte = load()

    def test_flat_table_has_zero_p90_and_is_dropped(self):
        decision, mean = self.nte.table_term_decision("zodiacal", "obtained", synthetic_table(150.0, 150.0), FAST)
        self.assertAlmostEqual(mean, 150.0, places=9)
        self.assertEqual(decision["decision"], "drop")
        self.assertAlmostEqual(decision["evidence"]["p90Mag"], 0.0, places=9)

    def test_table_varying_by_a_factor_of_two_is_adopted(self):
        decision, mean = self.nte.table_term_decision("zodiacal", "obtained", synthetic_table(100.0, 200.0), FAST)
        self.assertGreater(decision["evidence"]["p90Mag"], RESOLUTION_MAG)
        self.assertEqual(decision["decision"], "adopt")
        self.assertGreater(mean, 100.0)
        self.assertLess(mean, 200.0)

    def test_unavailable_table_is_dropped_with_the_reason_and_no_numbers(self):
        for name in ("zodiacal", "starlight"):
            decision, mean = self.nte.table_term_decision(name, "unavailable", None, FAST)
            self.assertEqual(decision["decision"], "drop")
            self.assertIn(DROP_NO_TABLE, decision["reason"])
            self.assertIsNone(decision["evidence"])
            self.assertIsNone(mean)
            self.assertTrue(decision["citation"])

    def test_airglow_p90_is_gamma_times_the_flux_percentile(self):
        flux = json.loads((DATA / "flux-monthly.json").read_text())
        months = [row["f107"] for row in flux["predicted"] if "2026-12" <= row["month"] <= "2030-12"]
        self.assertEqual(len(months), 49)
        deviations = sorted(abs(value - 129.0) for value in months)
        rank = 0.9 * (len(deviations) - 1)
        lo = int(math.floor(rank))
        expected = deviations[lo] + (deviations[min(lo + 1, len(deviations) - 1)] - deviations[lo]) * (rank - lo)
        evidence = self.nte.airglow_evidence(flux)
        central = evidence["predicted"]["byGamma"]["0.0028"]["p90Mag"]
        self.assertAlmostEqual(central, 0.0028 * expected, places=9)
        self.assertGreaterEqual(central, RESOLUTION_MAG)
        self.assertLess(evidence["predicted"]["byGamma"]["0.0017"]["p90Mag"], RESOLUTION_MAG)
        self.assertGreaterEqual(evidence["predicted"]["byGamma"]["0.0044"]["p90Mag"], RESOLUTION_MAG)
        self.assertGreaterEqual(evidence["observed"]["byGamma"]["0.0028"]["p90Mag"], RESOLUTION_MAG)


class OutputFiles(unittest.TestCase):
    def setUp(self):
        self.nte = load()

    def test_decisions_schema_and_airglow_adopted(self):
        decisions = json.loads((DATA / "natural-term-decisions.json").read_text())
        self.assertEqual(set(decisions["terms"]), set(TERMS))
        for name, term in decisions["terms"].items():
            self.assertIn(term["decision"], ("adopt", "drop", "not-modelled", "omit"), name)
            self.assertTrue(term["reason"], name)
            self.assertTrue(term["citation"], name)
            self.assertIn("evidence", term, name)
        self.assertEqual(decisions["terms"]["airglowSolarCycle"]["decision"], "adopt")
        self.assertEqual(decisions["terms"]["auroraBrightening"]["limitText"], AURORA_LIMIT_TEXT)
        self.assertEqual(set(decisions["enable"]), {"airglow", "zodiacal", "starlight"})
        outcome = json.loads((DATA / "leinert-source.json").read_text())["outcome"]
        for name in ("zodiacal", "starlight"):
            expected = "adopt" if outcome[name] == "obtained" else "drop"
            self.assertEqual(decisions["terms"][name]["decision"], expected, name)
            self.assertEqual(decisions["enable"][name], outcome[name] == "obtained" and expected == "adopt")
        self.assertTrue(decisions["enable"]["airglow"])

    def test_evidence_records_the_ensemble_means_or_null_with_a_reason(self):
        evidence = json.loads((DATA / "natural-term-evidence.json").read_text())
        outcome = json.loads((DATA / "leinert-source.json").read_text())["outcome"]
        ensemble = evidence["ensemble"]
        for key, name in (("zMean", "zodiacal"), ("iMean", "starlight")):
            if outcome[name] == "obtained":
                self.assertGreater(ensemble[key], 0.0)
            else:
                self.assertIsNone(ensemble[key])
                self.assertIn(DROP_NO_TABLE, ensemble[key + "Reason"])

    def test_a_fresh_run_reproduces_the_committed_files_byte_for_byte(self):
        evidence, decisions = self.nte.build_outputs()
        again = self.nte.build_outputs()
        self.assertEqual(self.nte.render(evidence), self.nte.render(again[0]))
        self.assertEqual(self.nte.render(decisions), self.nte.render(again[1]))
        self.assertEqual(self.nte.render(evidence), (DATA / "natural-term-evidence.json").read_text())
        self.assertEqual(self.nte.render(decisions), (DATA / "natural-term-decisions.json").read_text())


class NoaaFetch(unittest.TestCase):
    def setUp(self):
        self.nte = load()

    @staticmethod
    def observed(count=24):
        rows = []
        for index in range(count):
            year, month = divmod(2004 * 12 + 9 + index, 12)
            rows.append({"time-tag": f"{year}-{month + 1:02d}", "f10.7": 100.0 + index})
        return rows

    @staticmethod
    def predicted(count=24):
        rows = []
        for index in range(count):
            year, month = divmod(2026 * 12 + 5 + index, 12)
            rows.append({"time-tag": f"{year}-{month + 1:02d}", "predicted_f10.7": 110.0 - index, "high_f10.7": 120.0, "low_f10.7": 100.0})
        return rows

    def test_only_the_swpc_host_is_called_and_a_good_payload_is_accepted(self):
        calls = []

        def get(url):
            calls.append(url)
            return json.dumps(self.observed() if "f10-7cm-flux" in url else self.predicted()).encode()

        flux = self.nte.fetch_flux(get, today="2026-12-12")
        self.assertEqual(len(calls), 2)
        self.assertTrue(all(url.startswith("https://services.swpc.noaa.gov/json/solar-cycle/") for url in calls))
        self.assertEqual(len(flux["receipts"]), 2)
        for receipt in flux["receipts"]:
            self.assertEqual(set(receipt), {"bytes", "fetchedOn", "sha256", "url"})
        self.assertEqual(flux["observed"][0], {"f107": 100.0, "month": "2004-10"})

    def test_a_malformed_payload_writes_nothing(self):
        import tempfile

        bad = {"f10-7cm-flux": b'{"not": "a list"}', "predicted": json.dumps(self.predicted()).encode()}

        def get(url):
            return bad["f10-7cm-flux"] if "f10-7cm-flux" in url else bad["predicted"]

        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "flux-monthly.json"
            with self.assertRaises(ValueError):
                self.nte.refresh_flux(target, get)
            self.assertFalse(target.exists())
        with self.assertRaises(ValueError):
            self.nte.fetch_flux(lambda url: json.dumps([{"time-tag": "2004-10", "f10.7": float("nan")}] * 30).encode())

    def test_a_foreign_host_is_refused_before_any_call(self):
        called = []
        with self.assertRaises(ValueError):
            self.nte.get_json("https://example.com/x.json", lambda url: called.append(url) or b"[]")
        self.assertEqual(called, [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
