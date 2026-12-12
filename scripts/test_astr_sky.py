#!/usr/bin/env python3
"""Checks scripts/astr_sky.py against test/fixtures/astr_sky_model.vectors.json.

Run: python3 scripts/test_astr_sky.py

The model carries a calibration switch (CALIBRATION_ENABLED, docs/data/verdict/calibration-decisions.json). Every
vector-driven test runs twice: with the shipped switch on against the regenerated vectors, and with the switch patched
off against test/fixtures/astr_sky_model.uncalibrated.vectors.json, the verbatim file from before the calibration. The
identities that only hold without the calibration keep their old form in UncalibratedIdentitiesTest and have a
calibrated twin in CalibrationTest.
"""

import ast
import hashlib
import importlib
import json
import math
import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import astr_sky as s  # noqa: E402
import astr_zone  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
FIXTURES = ROOT / "test" / "fixtures"
V = json.loads((FIXTURES / "astr_sky_model.vectors.json").read_text())
V0 = json.loads((FIXTURES / "astr_sky_model.uncalibrated.vectors.json").read_text())
DECISIONS_PATH = ROOT / "docs" / "data" / "natural" / "natural-term-decisions.json"
CALIBRATION_DECISIONS_PATH = ROOT / "docs" / "data" / "verdict" / "calibration-decisions.json"
CONFIRMATION_PREREG = json.loads((ROOT / "docs" / "data" / "verdict" / "offset-confirmation-prereg.json").read_text())
FROZEN = CONFIRMATION_PREREG["frozenConstants"]
SQM_OFFSET = FROZEN["sqmOffset"]["value"]
CHART_OFFSET = FROZEN["chartOffset"]["value"]
G = 10.0 ** (0.4 * SQM_OFFSET)


def hour(row):
    return s.hour_quality(*row)


class _Switch:
    """Mixin: patch the calibration switch for each test and choose the vectors it is checked against."""

    VEC = V
    ON = True

    def setUp(self):
        patcher = mock.patch.object(s, "CALIBRATION_ENABLED", self.ON)
        patcher.start()
        self.addCleanup(patcher.stop)


class SkyModelCases(_Switch):
    def test_published_anchor(self):
        a = self.VEC["anchor"]
        v = s.moon_brightness_v(a["obs_zenith"], a["moon_zenith"], a["separation"], a["phase_angle"], a["k_v"])
        self.assertAlmostEqual(v, a["v"], delta=a["tolerance"])

    def test_numeric_tables(self):
        def check(key, fn, in_keys, out_key):
            t = self.VEC[key]["tolerance"]
            for c in self.VEC[key]["cases"]:
                self.assertAlmostEqual(fn(*[c[k] for k in in_keys]), c[out_key], delta=t, msg=str(c))
        check("scattering_airmass", s.scattering_airmass, ["zenith"], "x")
        check("phase_angle_from_illumination", s.phase_angle_from_illumination, ["illumination"], "degrees")
        check("pressure_ratio", s.pressure_ratio, ["elevation_m"], "ratio")
        check("extinction_k_v", s.extinction_k_v, ["aod550", "elevation_m"], "k")
        check("moon_brightness_v", s.moon_brightness_v, ["obs_zenith", "moon_zenith", "separation", "phase_angle", "k_v"], "v")
        check("moon_ratio", s.moon_ratio, ["obs_zenith", "moon_zenith", "separation", "phase_angle", "k_v"], "ratio")
        check("angular_separation", s.angular_separation_deg, ["alt1", "az1", "alt2", "az2"], "degrees")
        check("sqm_effective", s.sqm_effective, ["r_art", "b_moon"], "sqm")
        check("relative_star_count", s.relative_star_count, ["nelm"], "relative")

    def test_moon_below_horizon(self):
        self.assertTrue(math.isinf(s.moon_brightness_v(0, 90, 90, 0, 0.15)))
        self.assertEqual(s.moon_ratio(0, 95, 95, 0, 0.15), 0.0)

    def test_moon_is_brighter_when_fuller_and_higher(self):
        k = 0.15
        full_high = s.moon_ratio(0, 30, 30, 0, k)
        full_low = s.moon_ratio(0, 60, 60, 0, k)
        half_high = s.moon_ratio(0, 30, 30, 90, k)
        self.assertGreater(full_high, full_low)
        self.assertGreater(full_high, half_high)

    def test_sky_state(self):
        for c in self.VEC["sky_state"]:
            self.assertEqual(s.sky_state(c["cloud"], c["r_art"], c["r_eff"]), c["state"], c)

    def test_night_state(self):
        for c in self.VEC["night_state"]["cases"]:
            hours = [hour(r) for r in c["hours"]]
            res = s.night_state(hours)
            if c["state"] is None:
                self.assertIsNone(res, c["name"])
                continue
            self.assertEqual(res[0], c["state"], c["name"])
            self.assertEqual(None if res[1] is None else list(res[1]), c["window"], c["name"])

    def test_best_window(self):
        for c in self.VEC["best_window"]["cases"]:
            hours = [hour(r) for r in c["hours"]]
            res = s.best_window(hours)
            self.assertEqual(None if res is None else list(res), c["window"], c["name"])

    def test_window_share_is_golden_major(self):
        self.assertEqual(s.WINDOW_SHARE_MIN, 0.618)

    def test_window_share_boundaries(self):
        def night(clouds):
            return s.night_state([hour((True, c, 0, 0)) for c in clouds])

        self.assertEqual(night([.1, .1, .9, .1, .1, .1, .1, .1])[1], (3, 8))  # 5 of 8 = 0.625, kept
        self.assertIsNone(night([.5, .9, .1, .1, .1])[1])                    # 3 of 5 = 0.6, not
        self.assertIsNone(s.night_state([hour((False, .1, 0, 0)) for _ in range(6)]))  # no dark hour

    def test_instant_state(self):
        for c in self.VEC["instant_state"]:
            self.assertEqual(s.instant_state(hour(c["hour"])), c["state"], c)

    def test_why(self):
        for c in self.VEC["why"]["cases"]:
            w = s.why(c["cloud"], c["r_art"], c["r_eff"])
            self.assertEqual(w["primary"], c["primary"], c)
            self.assertAlmostEqual(w["light_loss"], c["light_loss"], delta=self.VEC["why"]["tolerance"])
            self.assertAlmostEqual(w["moon_loss"], c["moon_loss"], delta=self.VEC["why"]["tolerance"])

    def test_moon_hours(self):
        for c in self.VEC["moon_hours"]["cases"]:
            self.assertEqual(s.moon_hours(c["dark"], c["moon_altitude"]), (c["up"], c["down"]))

    def test_state_never_improves_when_moon_added(self):
        order = list(s.STATES)[:4]
        for r in (0, 0.2, 0.7, 2, 6, 15):
            for b in (0, 0.5, 3, 20, 80):
                dark = s.sky_state(0.1, r, r)
                moon = s.sky_state(0.1, r, r + b)
                if dark in order and moon in order:
                    self.assertGreaterEqual(order.index(moon), order.index(dark))


class SkyModelCalibratedTest(SkyModelCases, unittest.TestCase):
    VEC, ON = V, True


class SkyModelUncalibratedTest(SkyModelCases, unittest.TestCase):
    VEC, ON = V0, False


class AerosolCases(_Switch):
    def test_constants(self):
        c = self.VEC["aerosol_constants"]
        self.assertEqual(s.AOD_REFERENCE, c["aod_reference"])
        self.assertEqual(s.AOD_TESTED_MAX, c["aod_tested_max"])

    def test_aerosol_loss_mag(self):
        t = self.VEC["aerosol_loss_mag"]
        for c in t["cases"]:
            self.assertAlmostEqual(s.aerosol_loss_mag(c["aod550"]), c["loss"], delta=t["tolerance"], msg=str(c))
        self.assertEqual(s.aerosol_loss_mag(0.03), 0.0)
        self.assertEqual(s.aerosol_loss_mag(0.05), 0.0)
        self.assertEqual(s.aerosol_loss_mag(-1.0), 0.0)

    def test_sqm_from_nelm(self):
        t = self.VEC["sqm_from_nelm"]
        for c in t["cases"]:
            self.assertAlmostEqual(s.sqm_from_nelm(c["nelm"]), c["sqm"], delta=t["tolerance"], msg=str(c))
        for q in t["round_trip"]["sqm"]:
            self.assertAlmostEqual(s.sqm_from_nelm(s.nelm_from_sqm(q)), q, delta=t["round_trip"]["tolerance"])

    def test_extinction_with_aerosol(self):
        t = self.VEC["extinction_k_v_aerosol"]
        for c in t["cases"]:
            self.assertAlmostEqual(s.extinction_k_v(c["aod550"], c["elevation_m"]), c["k"], delta=t["tolerance"], msg=str(c))

    def test_iac_reference_check_is_clear_sky_only(self):
        c = self.VEC["iac_check"]
        self.assertIn("clear sky only", c["description"])
        self.assertIn("0.130", c["description"])
        self.assertLessEqual(abs(s.extinction_k_v(c["aod550"], c["elevation_m"]) - c["measured_k"]), c["tolerance"])

    def test_aerosol_hours(self):
        t = self.VEC["aerosol_hours"]
        for c in t["cases"]:
            h = s.hour_quality(c["dark"], c["cloud"], c["r_art"], c["b_moon"], s.aerosol_loss_mag(c["aod550"]))
            e = c["expected"]
            self.assertAlmostEqual(h["aerosol_loss"], e["aerosol_loss"], delta=t["tolerance"], msg=c["name"])
            self.assertAlmostEqual(h["nelm"], e["nelm"], delta=t["tolerance"], msg=c["name"])
            self.assertAlmostEqual(h["r_eq"], e["r_eq"], delta=t["tolerance"], msg=c["name"])
            self.assertEqual(h["usable"], e["usable"], c["name"])
            self.assertEqual(s.instant_state(h), e["state"], c["name"])
            if c.get("same_as_no_aerosol"):
                base = s.hour_quality(c["dark"], c["cloud"], c["r_art"], c["b_moon"])
                self.assertEqual(h, base, c["name"])

    def test_aerosol_in_tested_range(self):
        self.assertTrue(s.aerosol_in_tested_range(0.5))
        self.assertFalse(s.aerosol_in_tested_range(0.51))

    def test_moon_sensitivity_rows(self):
        t = self.VEC["aerosol_moon_sensitivity"]
        for r in t["rows"]:
            k = s.extinction_k_v(r["aod550"], r["elevation_m"])
            b = s.moon_ratio(0, r["moon_zenith"], r["moon_zenith"], r["phase_angle"], k)
            self.assertAlmostEqual(b, r["b_moon"], delta=t["tolerance"], msg=str(r))

    def test_moon_sensitivity_is_non_monotone_and_must_not_be_clamped(self):
        t = self.VEC["aerosol_moon_sensitivity"]
        for series in t["non_monotone_series"]:
            rows = sorted((r for r in t["rows"] if r["moon_zenith"] == series["moon_zenith"]
                           and r["phase_angle"] == series["phase_angle"]), key=lambda r: r["aod550"])
            values = [r["b_moon"] for r in rows]
            steps = [b - a for a, b in zip(values, values[1:])]
            self.assertTrue(any(d > 0 for d in steps), "b_moon should rise with AOD at first")
            self.assertTrue(any(d < 0 for d in steps), "b_moon should then fall with AOD")

    def test_aerosol_why(self):
        t = self.VEC["aerosol_why"]
        for c in t["cases"]:
            w = s.why(c["cloud"], c["r_art"], c["r_eff"], c["aerosol_loss"], c["r_eq"])
            self.assertEqual(w["primary"], c["primary"], c["name"])
            self.assertAlmostEqual(w["light_loss"], c["light_loss"], delta=t["tolerance"], msg=c["name"])
            self.assertAlmostEqual(w["moon_loss"], c["moon_loss"], delta=t["tolerance"], msg=c["name"])
            self.assertAlmostEqual(w["haze_loss"], c["haze_loss"], delta=t["tolerance"], msg=c["name"])

    def test_why_without_aerosol_arguments_is_unchanged(self):
        w = s.why(0.1, 0.0, 20.0)
        self.assertEqual(w["primary"], "moon")
        self.assertEqual(w["haze_loss"], 0.0)

    def test_aerosol_night_state(self):
        for c in self.VEC["aerosol_night_state"]["cases"]:
            hours = [s.hour_quality(h["dark"], h["cloud"], h["r_art"], h["b_moon"], s.aerosol_loss_mag(h["aod550"]))
                     for h in c["hours"]]
            res = s.night_state(hours)
            if c["state"] is None:
                self.assertIsNone(res, c["name"])
                continue
            self.assertEqual(res[0], c["state"], c["name"])
            self.assertEqual(None if res[1] is None else list(res[1]), c["window"], c["name"])

    def test_existing_keys_are_present(self):
        for key in ("anchor", "scattering_airmass", "extinction_k_v", "night_state", "why", "moon_hours"):
            self.assertIn(key, self.VEC)


class AerosolCalibratedTest(AerosolCases, unittest.TestCase):
    VEC, ON = V, True


class AerosolUncalibratedTest(AerosolCases, unittest.TestCase):
    VEC, ON = V0, False


DECISIONS = json.loads(DECISIONS_PATH.read_text())


class NaturalDecisionsTest(unittest.TestCase):
    """D-21 and D-38: the model carries exactly the terms docs/data/natural/natural-term-decisions.json adopts.
    A dropped term leaves only its switch-off constant, never a table, geometry or a placeholder."""

    def test_enable_flags_equal_the_decisions_file(self):
        e = DECISIONS["enable"]
        self.assertEqual(s.NATURAL_ENABLE_AIRGLOW, e["airglow"])
        self.assertEqual(s.NATURAL_ENABLE_ZODIACAL, e["zodiacal"])
        self.assertEqual(s.NATURAL_ENABLE_STARLIGHT, e["starlight"])
        for vectors in (V, V0):
            c = vectors["natural_constants"]
            self.assertEqual((c["enable_airglow"], c["enable_zodiacal"], c["enable_starlight"]),
                             (e["airglow"], e["zodiacal"], e["starlight"]))

    def test_enable_flags_follow_the_term_decisions(self):
        for term, flag in (("zodiacal", s.NATURAL_ENABLE_ZODIACAL), ("starlight", s.NATURAL_ENABLE_STARLIGHT)):
            self.assertEqual(DECISIONS["terms"][term]["decision"] == "adopt", flag, term)
            self.assertEqual(DECISIONS["enable"][term], flag, term)

    def test_a_dropped_term_leaves_no_table_geometry_or_placeholder(self):
        names = [n for n in dir(s) if not n.startswith("__")]
        for term, prefixes in (("zodiacal", ("ZODIACAL_", "zodiacal_", "Z_MEAN")),
                               ("starlight", ("STARLIGHT_", "starlight_", "I_MEAN", "natural_ladder"))):
            if DECISIONS["enable"][term]:
                continue
            for n in names:
                self.assertFalse(n.startswith(prefixes), f"{term} is dropped but {n} exists")
        if not (DECISIONS["enable"]["zodiacal"] or DECISIONS["enable"]["starlight"]):
            for n in ("days_since_j2000", "sun_ecliptic_longitude_deg", "zenith_equatorial_deg", "ecliptic_from_equatorial",
                      "galactic_from_equatorial", "helioecliptic_deg", "natural_deviation", "N22_S10V", "Z_MEAN", "I_MEAN"):
                self.assertFalse(hasattr(s, n), f"both terms are dropped but {n} exists")
            self.assertNotIn("natural_ladder", s.hour_quality.__code__.co_varnames[: s.hour_quality.__code__.co_argcount])
            for key in ("natural_geometry", "natural_tables", "natural_zodiacal", "natural_starlight", "natural_ensemble",
                        "natural_term", "natural_state_ladder"):
                self.assertNotIn(key, V, key)

    def test_the_airglow_only_model_is_unchanged(self):
        # With both diffuse terms dropped the natural term is the airglow term alone.
        self.assertEqual(s.natural_term(None), 1.0)
        for f30 in (70.3, 129.0, 245.6):
            self.assertEqual(s.natural_term(f30), max(s.NATURAL_MIN, 1.0 + s.delta_airglow(f30)))


class NaturalTermCases(_Switch):
    """Phase 14.1: the solar-cycle airglow term, a deviation from the 22.0 convention."""

    def test_constants(self):
        c = self.VEC["natural_constants"]
        self.assertEqual(s.GAMMA_MAG_PER_SFU, c["gamma_mag_per_sfu"])
        self.assertEqual(s.F_REF, c["f_ref"])
        self.assertEqual(s.NATURAL_MIN, c["natural_min"])
        self.assertEqual(s.NATURAL_ENABLE_AIRGLOW, c["enable_airglow"])
        self.assertEqual(s.NATURAL_ENABLE_ZODIACAL, c["enable_zodiacal"])
        self.assertEqual(s.NATURAL_ENABLE_STARLIGHT, c["enable_starlight"])
        self.assertEqual(c["resolvable_mag"], 0.13)
        for word in ("Patat 2008", "Noll 2012", "unverified", "0.1304"):
            self.assertIn(word, c["description"])

    def test_the_term_is_zero_at_the_reference_and_exactly_one(self):
        self.assertEqual(s.delta_airglow(129), 0.0)
        self.assertEqual(s.natural_term(129), 1.0)
        self.assertEqual(s.natural_term(None), 1.0)
        self.assertEqual(s.natural_term(), 1.0)
        for bad in (float("nan"), float("inf"), float("-inf")):
            self.assertEqual(s.natural_term(bad), 1.0, "a missing or unusable flux is the reference, never zero flux")

    def test_the_term_never_falls_below_the_floor(self):
        self.assertEqual(s.natural_term(-1000.0), s.NATURAL_MIN)
        self.assertGreaterEqual(s.natural_term(0.0), s.NATURAL_MIN)

    def test_natural_airglow(self):
        t = self.VEC["natural_airglow"]
        for c in t["cases"]:
            self.assertAlmostEqual(s.delta_airglow(c["f30"]), c["delta"], delta=t["tolerance"], msg=str(c))
            self.assertAlmostEqual(s.natural_term(c["f30"]), c["natural"], delta=t["tolerance"], msg=str(c))
            if c.get("same_as_no_natural"):
                self.assertEqual(c["delta"], 0.0)
                self.assertEqual(c["natural"], 1.0)
                self.assertEqual(s.natural_term(c["f30"]), 1.0)

    def _hour(self, c, with_natural=True):
        aod = c["aod550"]
        loss = 0.0 if aod is None else s.aerosol_loss_mag(aod)
        if with_natural:
            return s.hour_quality(c["dark"], c["cloud"], c["r_art"], c["b_moon"], loss, natural=c["natural"])
        return s.hour_quality(c["dark"], c["cloud"], c["r_art"], c["b_moon"], loss)

    def test_natural_hours(self):
        t = self.VEC["natural_hours"]
        for c in t["cases"]:
            h = self._hour(c)
            e = c["expected"]
            self.assertAlmostEqual(h["sqm"], e["sqm"], delta=t["tolerance"], msg=c["name"])
            self.assertAlmostEqual(h["nelm"], e["nelm"], delta=t["tolerance"], msg=c["name"])
            self.assertAlmostEqual(h["r_eq"], e["r_eq"], delta=t["tolerance"], msg=c["name"])
            self.assertEqual(h["usable"], e["usable"], c["name"])
            self.assertEqual(h["natural"], c["natural"], c["name"])
            self.assertEqual(s.instant_state(h), e["state"], c["name"])
            if c.get("same_as_no_natural"):
                self.assertEqual(h, self._hour(c, with_natural=False), c["name"])

    def test_natural_hours_window_cases(self):
        t = self.VEC["natural_hours"]
        for c in t["window_cases"]:
            hours = [s.hour_quality(h["dark"], h["cloud"], h["r_art"], h["b_moon"],
                                    0.0 if h["aod550"] is None else s.aerosol_loss_mag(h["aod550"]), c["natural"])
                     for h in c["hours"]]
            bw = s.best_window(hours)
            self.assertEqual(None if bw is None else list(bw), c["best_window"], c["name"])
            res = s.night_state(hours)
            self.assertEqual(None if res is None else res[0], c["state"], c["name"])
            self.assertEqual(None if res is None or res[1] is None else list(res[1]), c["window"], c["name"])

    def test_equal_utility_windows_keep_the_earlier_one(self):
        c = next(c for c in self.VEC["natural_hours"]["window_cases"] if "equal-utility" in c["name"])
        self.assertEqual(c["best_window"], [0, 3])

    def test_a_flux_moves_the_state_at_a_ladder_edge(self):
        base = next(c for c in self.VEC["natural_hours"]["cases"] if c["name"] == "zone 1, natural 1.0")
        high = next(c for c in self.VEC["natural_hours"]["cases"] if "200 sfu: the state is worse" in c["name"])
        self.assertEqual(base["r_art"], high["r_art"])
        self.assertNotEqual(base["expected"]["state"], high["expected"]["state"])

    def test_natural_why(self):
        t = self.VEC["natural_why"]
        for c in t["cases"]:
            w = s.why(c["cloud"], c["r_art"], c["r_eff"], c["aerosol_loss"], c["r_eq"], c["natural"])
            self.assertEqual(w["primary"], c["primary"], c["name"])
            self.assertAlmostEqual(w["light_loss"], c["light_loss"], delta=t["tolerance"], msg=c["name"])
            self.assertAlmostEqual(w["moon_loss"], c["moon_loss"], delta=t["tolerance"], msg=c["name"])
            self.assertAlmostEqual(w["haze_loss"], c["haze_loss"], delta=t["tolerance"], msg=c["name"])

    def test_the_new_keys_do_not_disturb_the_old_ones(self):
        for key in ("natural_constants", "natural_airglow", "natural_hours", "natural_why", "aerosol_hours", "why"):
            self.assertIn(key, self.VEC)


class NaturalTermCalibratedTest(NaturalTermCases, unittest.TestCase):
    VEC, ON = V, True


class NaturalTermUncalibratedTest(NaturalTermCases, unittest.TestCase):
    VEC, ON = V0, False


class UncalibratedIdentitiesTest(_Switch, unittest.TestCase):
    """The identities that only hold without the calibration, in their old form, with the switch off. Each has a
    calibrated twin in CalibrationTest."""

    VEC, ON = V0, False

    def test_no_aerosol_loss_keeps_r_eq_exact_and_nelm_falls_by_the_loss(self):
        h0 = s.hour_quality(True, 0.1, 0.9, 0.3)
        self.assertEqual(h0["r_eq"], 0.9 + 0.3)
        self.assertEqual(h0["aerosol_loss"], 0.0)
        h1 = s.hour_quality(True, 0.1, 0.9, 0.3, 0.4)
        self.assertAlmostEqual(h0["nelm"] - h1["nelm"], 0.4, delta=1e-12)
        self.assertEqual(h1["sqm"], h0["sqm"], "extinction never dims the sky brightness")
        self.assertGreater(h1["r_eq"], h0["r_eq"])

    def test_haze_can_flip_usable(self):
        self.assertTrue(s.hour_quality(True, 0.1, 0.1, 40.0, 0.0)["usable"])
        self.assertFalse(s.hour_quality(True, 0.1, 0.1, 40.0, 1.0)["usable"])

    def test_r_eq_carries_the_natural_deviation(self):
        h = s.hour_quality(True, 0.1, 0.9, 0.3, natural=1.2)
        self.assertAlmostEqual(h["r_eq"], 0.9 + 0.3 + 0.2, delta=1e-12)
        self.assertEqual(s.hour_quality(True, 0.1, 0.9, 0.3, natural=0.5)["r_eq"], 0.9 + 0.3 - 0.5)
        self.assertEqual(s.hour_quality(True, 0.1, 0.0, 0.0, natural=0.5)["r_eq"], 0.0, "r_eq is never negative")

    def test_omitted_natural_is_bit_identical(self):
        self.assertEqual(s.sqm_effective(0.9, 0.3), s.sqm_effective(0.9, 0.3, 0.0, natural=1.0))
        self.assertEqual(s.hour_quality(True, 0.1, 0.9, 0.3), s.hour_quality(True, 0.1, 0.9, 0.3, 0.0, 1.0))
        self.assertEqual(s.hour_quality(True, 0.1, 0.9, 0.3)["r_eq"], 0.9 + 0.3)
        self.assertEqual(s.why(0.1, 0.0, 20.0), s.why(0.1, 0.0, 20.0, 0.0, None, 1.0))
        self.assertEqual(s.why(0.1, 0.0, 0.0)["light_loss"], 0.0)

    def test_switch_off_leaves_every_offset_at_zero(self):
        self.assertEqual(s.calibrated_ratios(0.9, 0.3, 1.2), (0.9, 0.3))
        self.assertEqual(s.sqm_effective(0.9, 0.3, natural=1.2), 22.0 - 2.5 * math.log10(1.2 + 0.9 + 0.3))
        h = s.hour_quality(True, 0.1, 0.9, 0.3, natural=1.2)
        self.assertEqual(h["nelm"], astr_zone.nelm_from_sqm(h["sqm"]))
        self.assertEqual((h["r_art"], h["b_moon"]), (0.9, 0.3))


def zone_representatives():
    """The nine representative zone ratios: 0, the geometric mean of consecutive zone edges, twice the last edge."""
    edges = astr_zone.EDGES
    return [0.0] + [math.sqrt(a * b) for a, b in zip(edges, edges[1:])] + [edges[-1] * 2.0]


class CalibrationTest(_Switch, unittest.TestCase):
    """The calibration (docs/astr_sky_synthesis.md section 2 and 8): P-1 the SQM offset is a brightness factor on the
    total, P-2 the chart offset reaches only the reported limiting magnitude, P-3 one pinned switch."""

    VEC, ON = V, True

    # Behaviour 1: the nine representative zone ratios, clear sky, no moon, natural 1.
    def test_only_zone_3_and_zone_5_change_state_at_their_representative_ratios(self):
        changed = {}
        for zone, r in enumerate(zone_representatives(), start=1):
            r_on, b_on = s.calibrated_ratios(r, 0.0)
            on = s.sky_state(0.0, r_on, r_on + b_on)
            with mock.patch.object(s, "CALIBRATION_ENABLED", False):
                off = s.sky_state(0.0, r, r)
            if on != off:
                changed[zone] = (off, on)
        self.assertEqual(changed, {3: ("milkyWayVisible", "starrySkies"), 5: ("starrySkies", "planetsVisible")})

    def test_zone_3_and_5_ratios_move_as_documented(self):
        reps = zone_representatives()
        self.assertAlmostEqual(reps[2], 0.9051, places=4)
        self.assertAlmostEqual(s.calibrated_ratios(reps[2], 0.0)[0], 1.5358, places=4)
        self.assertAlmostEqual(reps[4], 3.6204, places=4)
        self.assertAlmostEqual(s.calibrated_ratios(reps[4], 0.0)[0], 5.1500, places=4)

    # Behaviour 2: the switch-off reference file is the verbatim pre-change file.
    def test_the_uncalibrated_copy_hashes_to_the_preregistered_value(self):
        prereg = json.loads((ROOT / "docs" / "data" / "verdict" / "preregistration.json").read_text())
        recorded = next(f["sha256"] for f in prereg["inputs"]["modelUnderTest"]["files"]
                        if f["path"] == "test/fixtures/astr_sky_model.vectors.json")
        actual = hashlib.sha256((FIXTURES / "astr_sky_model.uncalibrated.vectors.json").read_bytes()).hexdigest()
        self.assertEqual(actual, recorded)
        self.assertTrue(recorded.startswith("59a3b391"))

    # Behaviour 3: the hour identities.
    def test_hour_quality_identities(self):
        h = s.hour_quality(True, 0.1, 0.9, 0.3)
        self.assertAlmostEqual(h["r_art"], G * (1.0 + 0.9) - 1.0, delta=1e-12)
        self.assertAlmostEqual(h["b_moon"], G * 0.3, delta=1e-12)
        self.assertAlmostEqual(h["r_eq"], G * (1.0 + 0.9 + 0.3) - 1.0, delta=1e-12)
        sqm = 22.0 - 2.5 * math.log10(2.2) - SQM_OFFSET
        self.assertAlmostEqual(h["sqm"], sqm, delta=1e-12)
        self.assertAlmostEqual(h["nelm"], astr_zone.nelm_from_sqm(sqm) + CHART_OFFSET, delta=1e-12)
        self.assertAlmostEqual(astr_zone.nelm_from_sqm(sqm) - h["nelm"], 0.2106, places=4)

    def test_the_offset_is_applied_once_to_raw_ratios(self):
        # sqm_effective takes raw ratios and subtracts the SQM offset once.
        self.assertAlmostEqual(s.sqm_effective(0.9, 0.3), 22.0 - 2.5 * math.log10(2.2) - SQM_OFFSET, delta=1e-12)
        self.assertAlmostEqual(s.sqm_effective(0.9, 0.3, natural=1.2), 22.0 - 2.5 * math.log10(2.4) - SQM_OFFSET, delta=1e-12)
        self.assertAlmostEqual(s.sqm_effective(0.0), 22.0 - SQM_OFFSET, delta=1e-12)

    def test_calibrated_ratios_formula(self):
        for r, b, n in ((0.9, 0.3, 1.0), (0.0, 0.0, 0.5), (12.0, 3.0, 1.2), (0.1, 40.0, 1.0)):
            ra, bb = s.calibrated_ratios(r, b, n)
            self.assertAlmostEqual(ra, G * (n + r) - n, delta=1e-12)
            self.assertAlmostEqual(bb, G * b, delta=1e-12)
        self.assertEqual(s.calibrated_ratios(0.9, 0.3), s.calibrated_ratios(0.9, 0.3, 1.0))

    # Behaviour 4: the chart offset never reaches a state.
    def test_the_chart_offset_never_reaches_a_state(self):
        grid = [(dark, c, r, b, loss, n)
                for dark in (True, False)
                for c in (0.0, 0.3, 0.6, 0.7, 0.8)
                for r in (0.0, 0.1, 0.9, 3.0, 12.0, 30.0)
                for b in [0.0, 0.3, 3.0, 20.0] + [30.0 + 0.5 * i for i in range(0, 41)]
                for loss in (0.0, 0.2, 1.0)
                for n in (1.0, 1.2)]
        flipped = 0
        for dark, c, r, b, loss, n in grid:
            real = s.hour_quality(dark, c, r, b, loss, n)
            with mock.patch.object(s, "CHART_OFFSET_MAG", 0.0):
                none = s.hour_quality(dark, c, r, b, loss, n)
            for key in ("r_art", "b_moon", "r_eq", "sqm", "aerosol_loss", "natural", "dark", "cloud"):
                self.assertEqual(real[key], none[key], (key, dark, c, r, b, loss, n))
            self.assertEqual(s.instant_state(real), s.instant_state(none), (dark, c, r, b, loss, n))
            self.assertAlmostEqual(real["nelm"] - none["nelm"], CHART_OFFSET, delta=1e-12)
            flipped += real["usable"] != none["usable"]
        self.assertGreater(flipped, 0, "at least one grid hour flips usable only because of the chart offset")

    def test_a_chart_offset_only_flip_is_a_cutoff_effect(self):
        # nelm before the chart offset is 3.675 (above the 3.5 cutoff); the reported nelm is 3.464 (below).
        h = s.hour_quality(True, 0.1, 0.1, 40.0, 0.0)
        self.assertGreaterEqual(h["nelm"] - CHART_OFFSET, s.NELM_USABLE_MIN)
        self.assertLess(h["nelm"], s.NELM_USABLE_MIN)
        self.assertFalse(h["usable"])
        self.assertEqual(s.NELM_USABLE_MIN, 3.5)

    def test_utility_carries_the_uniform_chart_factor(self):
        h = s.hour_quality(True, 0.1, 0.1, 0.0)
        with mock.patch.object(s, "CHART_OFFSET_MAG", 0.0):
            h0 = s.hour_quality(True, 0.1, 0.1, 0.0)
        self.assertAlmostEqual(h["utility"] / h0["utility"], 10.0 ** (s.STAR_COUNT_SLOPE * CHART_OFFSET), delta=1e-12)

    # Behaviour 5: r_eq with haze never uses the chart-shifted limiting magnitude.
    def test_r_eq_with_haze_uses_the_limiting_magnitude_without_the_chart_offset(self):
        for loss in (0.05, 0.4, 1.0):
            h = s.hour_quality(True, 0.1, 0.9, 0.3, loss)
            expected = astr_zone.ratio_from_sqm(s.sqm_from_nelm(h["nelm"] - CHART_OFFSET))
            self.assertAlmostEqual(h["r_eq"], expected, delta=1e-12)
            shifted = astr_zone.ratio_from_sqm(s.sqm_from_nelm(h["nelm"]))
            self.assertNotAlmostEqual(h["r_eq"], shifted, delta=1e-3)
            self.assertGreater(h["r_eq"], s.hour_quality(True, 0.1, 0.9, 0.3)["r_eq"])

    # Behaviour 6: why() never subtracts the SQM offset a second time.
    def test_why_on_calibrated_hour_means_gives_the_losses_of_the_unchanged_vectors(self):
        t = V0["why"]
        for c in t["cases"]:
            w = s.why(c["cloud"], c["r_art"], c["r_eff"])
            self.assertAlmostEqual(w["light_loss"], c["light_loss"], delta=t["tolerance"], msg=str(c))
            self.assertAlmostEqual(w["moon_loss"], c["moon_loss"], delta=t["tolerance"], msg=str(c))
            self.assertEqual(w["primary"], c["primary"], c)
        for key in ("why", "aerosol_why", "natural_why"):
            self.assertEqual(V[key], V0[key], f"the {key} vectors did not change")

    def test_why_measures_losses_with_an_offset_free_helper(self):
        for n in (1.0, 1.2):
            w = s.why(0.1, 3.0, 20.0, 0.0, None, n)
            nelm = lambda ratio: astr_zone.nelm_from_sqm(22.0 - 2.5 * math.log10(n + max(ratio, 0.0)))  # noqa: E731
            self.assertAlmostEqual(w["light_loss"], nelm(0.0) - nelm(3.0), delta=1e-12)
            self.assertAlmostEqual(w["moon_loss"], nelm(3.0) - nelm(20.0), delta=1e-12)

    # The calibrated twins of the identities that only held without the calibration.
    def test_no_aerosol_loss_keeps_r_eq_exact_and_nelm_falls_by_the_loss(self):
        h0 = s.hour_quality(True, 0.1, 0.9, 0.3)
        self.assertAlmostEqual(h0["r_eq"], G * (1.0 + 0.9 + 0.3) - 1.0, delta=1e-12)
        self.assertAlmostEqual(h0["r_eq"], h0["r_art"] + h0["b_moon"], delta=1e-12)
        self.assertEqual(h0["aerosol_loss"], 0.0)
        h1 = s.hour_quality(True, 0.1, 0.9, 0.3, 0.4)
        self.assertAlmostEqual(h0["nelm"] - h1["nelm"], 0.4, delta=1e-12)
        self.assertEqual(h1["sqm"], h0["sqm"], "extinction never dims the sky brightness")
        self.assertGreater(h1["r_eq"], h0["r_eq"])

    def test_haze_can_flip_usable(self):
        # Inputs near the cutoff, computed by the reference: reported nelm 3.511 with no haze, 2.511 with 1.0 mag.
        self.assertTrue(s.hour_quality(True, 0.1, 0.1, 38.0, 0.0)["usable"])
        self.assertAlmostEqual(s.hour_quality(True, 0.1, 0.1, 38.0, 0.0)["nelm"], 3.5109, places=4)
        self.assertFalse(s.hour_quality(True, 0.1, 0.1, 38.0, 1.0)["usable"])

    def test_r_eq_carries_the_natural_deviation(self):
        h = s.hour_quality(True, 0.1, 0.9, 0.3, natural=1.2)
        self.assertAlmostEqual(h["r_eq"], G * (1.2 + 0.9 + 0.3) - 1.0, delta=1e-12)
        self.assertAlmostEqual(h["r_eq"], h["r_art"] + h["b_moon"] + 0.2, delta=1e-12)
        self.assertAlmostEqual(s.hour_quality(True, 0.1, 0.9, 0.3, natural=0.5)["r_eq"], G * (0.5 + 0.9 + 0.3) - 1.0, delta=1e-12)
        self.assertEqual(s.hour_quality(True, 0.1, 0.0, 0.0, natural=0.5)["r_eq"], 0.0, "r_eq is never negative")

    def test_omitted_natural_is_bit_identical(self):
        self.assertEqual(s.sqm_effective(0.9, 0.3), s.sqm_effective(0.9, 0.3, 0.0, natural=1.0))
        self.assertEqual(s.hour_quality(True, 0.1, 0.9, 0.3), s.hour_quality(True, 0.1, 0.9, 0.3, 0.0, 1.0))
        self.assertAlmostEqual(s.hour_quality(True, 0.1, 0.9, 0.3)["r_eq"], G * 2.2 - 1.0, delta=1e-12)
        self.assertEqual(s.why(0.1, 0.0, 20.0), s.why(0.1, 0.0, 20.0, 0.0, None, 1.0))
        self.assertEqual(s.why(0.1, 0.0, 0.0)["light_loss"], 0.0)

    # Behaviour 7: constants, decisions file, vectors.
    def test_constants_equal_the_frozen_constants(self):
        self.assertEqual(s.SQM_OFFSET_MAG, SQM_OFFSET)
        self.assertEqual(s.CHART_OFFSET_MAG, CHART_OFFSET)
        self.assertIs(s.CALIBRATION_ENABLED, True)
        self.assertAlmostEqual(s.sqm_brightness_factor(), G, delta=1e-15)
        with mock.patch.object(s, "SQM_OFFSET_MAG", 0.5):
            self.assertAlmostEqual(s.sqm_brightness_factor(), 10.0 ** 0.2, delta=1e-15)
        with mock.patch.object(s, "CALIBRATION_ENABLED", False):
            self.assertEqual(s.sqm_brightness_factor(), 1.0)

    def test_constants_equal_the_decisions_file_and_the_vectors(self):
        d = json.loads(CALIBRATION_DECISIONS_PATH.read_text())
        self.assertEqual(s.CALIBRATION_ENABLED, d["enable"]["calibration"])
        self.assertEqual(s.SQM_OFFSET_MAG, d["constants"]["sqmOffsetMag"])
        self.assertEqual(s.CHART_OFFSET_MAG, d["constants"]["chartOffsetMag"])
        self.assertEqual(d["constants"]["sqmOffsetMag"], SQM_OFFSET)
        self.assertEqual(d["constants"]["chartOffsetMag"], CHART_OFFSET)
        self.assertEqual(d["frozenSource"]["path"], "docs/data/verdict/offset-confirmation-prereg.json")
        self.assertEqual(d["frozenSource"]["key"], "frozenConstants")
        self.assertEqual(d["frozenSource"]["sha256"],
                         hashlib.sha256((ROOT / d["frozenSource"]["path"]).read_bytes()).hexdigest())
        self.assertEqual(d["uncalibratedModelCommit"], "50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6")
        self.assertEqual(d["uncalibratedVectorsCopy"]["sha256"],
                         hashlib.sha256((FIXTURES / "astr_sky_model.uncalibrated.vectors.json").read_bytes()).hexdigest())
        self.assertIn("not a physical explanation", d["label"])
        c = V["calibration_constants"]
        self.assertEqual(c["enabled"], s.CALIBRATION_ENABLED)
        self.assertEqual(c["sqm_offset_mag"], s.SQM_OFFSET_MAG)
        self.assertEqual(c["chart_offset_mag"], s.CHART_OFFSET_MAG)
        self.assertAlmostEqual(c["brightness_factor"], G, delta=c["tolerance"])
        for word in ("calibration", "not a physical explanation"):
            self.assertIn(word, c["description"])

    def test_calibration_constants_are_not_in_the_old_vectors(self):
        for key in ("calibration_constants", "calibration_ratios", "calibration_zone_states", "calibration_hours"):
            self.assertIn(key, V, key)
            self.assertNotIn(key, V0, key)

    def test_calibration_ratios_vectors(self):
        t = V["calibration_ratios"]
        for c in t["cases"]:
            ra, bb = s.calibrated_ratios(c["r_art"], c["b_moon"], c["natural"])
            self.assertAlmostEqual(ra, c["calibrated_r_art"], delta=t["tolerance"], msg=str(c))
            self.assertAlmostEqual(bb, c["calibrated_b_moon"], delta=t["tolerance"], msg=str(c))

    def test_calibration_zone_states_vectors(self):
        t = V["calibration_zone_states"]
        self.assertEqual(len(t["cases"]), 9)
        for c, r in zip(t["cases"], zone_representatives()):
            self.assertAlmostEqual(c["r"], r, delta=1e-12, msg=str(c))
            ra, bb = s.calibrated_ratios(c["r"], 0.0)
            self.assertAlmostEqual(ra, c["calibrated_r"], delta=t["tolerance"], msg=str(c))
            self.assertEqual(s.sky_state(0.0, ra, ra + bb), c["state_on"], c)
            with mock.patch.object(s, "CALIBRATION_ENABLED", False):
                self.assertEqual(s.sky_state(0.0, c["r"], c["r"]), c["state_off"], c)
        self.assertEqual([c["zone"] for c in t["cases"] if c["state_on"] != c["state_off"]], [3, 5])

    def test_calibration_hours_vectors(self):
        t = V["calibration_hours"]
        names = " ".join(c["name"] for c in t["cases"])
        for word in ("haze", "chart offset", "zone 9"):
            self.assertIn(word, names)
        for c in t["cases"]:
            loss = 0.0 if c["aod550"] is None else s.aerosol_loss_mag(c["aod550"])
            h = s.hour_quality(c["dark"], c["cloud"], c["r_art"], c["b_moon"], loss, c["natural"])
            e = c["expected"]
            for key in ("sqm", "nelm", "r_art", "b_moon", "r_eq"):
                self.assertAlmostEqual(h[key], e[key], delta=t["tolerance"], msg=f"{c['name']} {key}")
            self.assertEqual(h["usable"], e["usable"], c["name"])
            self.assertEqual(s.instant_state(h), e["state"], c["name"])

    def test_a_state_is_never_decided_by_cross_language_rounding(self):
        regen = importlib.import_module("regenerate_sky_vectors")
        self.assertGreater(regen.smallest_relative_edge_distance(V), 1e-9)


class RegenerationScriptTest(unittest.TestCase):
    """scripts/regenerate_sky_vectors.py is the only writer of the shared vectors."""

    NETWORK = {"socket", "ssl", "urllib", "http", "requests", "httpx", "aiohttp", "ftplib", "smtplib", "telnetlib",
               "xmlrpc", "websocket", "websockets"}

    @classmethod
    def setUpClass(cls):
        cls.path = Path(__file__).resolve().parent / "regenerate_sky_vectors.py"

    def test_it_imports_no_network_module(self):
        tree = ast.parse(self.path.read_text())
        modules = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                modules.update(a.name.split(".")[0] for a in node.names)
            elif isinstance(node, ast.ImportFrom) and node.module:
                modules.add(node.module.split(".")[0])
        self.assertFalse(modules & self.NETWORK, modules & self.NETWORK)

    def test_it_writes_only_the_shared_vectors_file(self):
        tree = ast.parse(self.path.read_text())
        writes = [n for n in ast.walk(tree) if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute)
                  and n.func.attr in ("write_text", "write_bytes", "write", "unlink", "rename", "replace", "mkdir", "open")]
        self.assertEqual(len(writes), 1, [ast.dump(w)[:80] for w in writes])
        self.assertEqual(writes[0].func.attr, "write_text")
        self.assertIsInstance(writes[0].func.value, ast.Name)
        self.assertEqual(writes[0].func.value.id, "VECTORS_PATH")
        regen = importlib.import_module("regenerate_sky_vectors")
        self.assertEqual(regen.VECTORS_PATH, FIXTURES / "astr_sky_model.vectors.json")

    def test_the_committed_vectors_are_what_the_reference_produces(self):
        regen = importlib.import_module("regenerate_sky_vectors")
        self.assertEqual(regen.render(regen.regenerate(V)), (FIXTURES / "astr_sky_model.vectors.json").read_text())

    def test_regenerating_the_uncalibrated_copy_with_the_switch_off_is_byte_identical(self):
        regen = importlib.import_module("regenerate_sky_vectors")
        with mock.patch.object(s, "CALIBRATION_ENABLED", False):
            out = regen.render(regen.recompute(V0))
        self.assertEqual(out, (FIXTURES / "astr_sky_model.uncalibrated.vectors.json").read_text())


if __name__ == "__main__":
    unittest.main(verbosity=2)
