#!/usr/bin/env python3
"""Checks scripts/astr_sky.py against test/fixtures/astr_sky_model.vectors.json.

Run: python3 scripts/test_astr_sky.py
"""

import json
import math
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import astr_sky as s  # noqa: E402

V = json.loads((Path(__file__).resolve().parent.parent / "test" / "fixtures" / "astr_sky_model.vectors.json").read_text())


def hour(row):
    return s.hour_quality(*row)


class SkyModelTest(unittest.TestCase):
    def test_published_anchor(self):
        a = V["anchor"]
        v = s.moon_brightness_v(a["obs_zenith"], a["moon_zenith"], a["separation"], a["phase_angle"], a["k_v"])
        self.assertAlmostEqual(v, a["v"], delta=a["tolerance"])

    def test_numeric_tables(self):
        def check(key, fn, in_keys, out_key):
            t = V[key]["tolerance"]
            for c in V[key]["cases"]:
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
        for c in V["sky_state"]:
            self.assertEqual(s.sky_state(c["cloud"], c["r_art"], c["r_eff"]), c["state"], c)

    def test_night_state(self):
        for c in V["night_state"]["cases"]:
            hours = [hour(r) for r in c["hours"]]
            res = s.night_state(hours)
            if c["state"] is None:
                self.assertIsNone(res, c["name"])
                continue
            self.assertEqual(res[0], c["state"], c["name"])
            self.assertEqual(None if res[1] is None else list(res[1]), c["window"], c["name"])

    def test_best_window(self):
        for c in V["best_window"]["cases"]:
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
        for c in V["instant_state"]:
            self.assertEqual(s.instant_state(hour(c["hour"])), c["state"], c)

    def test_why(self):
        for c in V["why"]["cases"]:
            w = s.why(c["cloud"], c["r_art"], c["r_eff"])
            self.assertEqual(w["primary"], c["primary"], c)
            self.assertAlmostEqual(w["light_loss"], c["light_loss"], delta=V["why"]["tolerance"])
            self.assertAlmostEqual(w["moon_loss"], c["moon_loss"], delta=V["why"]["tolerance"])

    def test_moon_hours(self):
        for c in V["moon_hours"]["cases"]:
            self.assertEqual(s.moon_hours(c["dark"], c["moon_altitude"]), (c["up"], c["down"]))

    def test_state_never_improves_when_moon_added(self):
        order = list(s.STATES)[:4]
        for r in (0, 0.2, 0.7, 2, 6, 15):
            for b in (0, 0.5, 3, 20, 80):
                dark = s.sky_state(0.1, r, r)
                moon = s.sky_state(0.1, r, r + b)
                if dark in order and moon in order:
                    self.assertGreaterEqual(order.index(moon), order.index(dark))


class AerosolModelTest(unittest.TestCase):
    def test_constants(self):
        c = V["aerosol_constants"]
        self.assertEqual(s.AOD_REFERENCE, c["aod_reference"])
        self.assertEqual(s.AOD_TESTED_MAX, c["aod_tested_max"])

    def test_aerosol_loss_mag(self):
        t = V["aerosol_loss_mag"]
        for c in t["cases"]:
            self.assertAlmostEqual(s.aerosol_loss_mag(c["aod550"]), c["loss"], delta=t["tolerance"], msg=str(c))
        self.assertEqual(s.aerosol_loss_mag(0.03), 0.0)
        self.assertEqual(s.aerosol_loss_mag(0.05), 0.0)
        self.assertEqual(s.aerosol_loss_mag(-1.0), 0.0)

    def test_sqm_from_nelm(self):
        t = V["sqm_from_nelm"]
        for c in t["cases"]:
            self.assertAlmostEqual(s.sqm_from_nelm(c["nelm"]), c["sqm"], delta=t["tolerance"], msg=str(c))
        for q in t["round_trip"]["sqm"]:
            self.assertAlmostEqual(s.sqm_from_nelm(s.nelm_from_sqm(q)), q, delta=t["round_trip"]["tolerance"])

    def test_extinction_with_aerosol(self):
        t = V["extinction_k_v_aerosol"]
        for c in t["cases"]:
            self.assertAlmostEqual(s.extinction_k_v(c["aod550"], c["elevation_m"]), c["k"], delta=t["tolerance"], msg=str(c))

    def test_iac_reference_check_is_clear_sky_only(self):
        c = V["iac_check"]
        self.assertIn("clear sky only", c["description"])
        self.assertIn("0.130", c["description"])
        self.assertLessEqual(abs(s.extinction_k_v(c["aod550"], c["elevation_m"]) - c["measured_k"]), c["tolerance"])

    def test_aerosol_hours(self):
        t = V["aerosol_hours"]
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

    def test_aerosol_in_tested_range(self):
        self.assertTrue(s.aerosol_in_tested_range(0.5))
        self.assertFalse(s.aerosol_in_tested_range(0.51))

    def test_moon_sensitivity_rows(self):
        t = V["aerosol_moon_sensitivity"]
        for r in t["rows"]:
            k = s.extinction_k_v(r["aod550"], r["elevation_m"])
            b = s.moon_ratio(0, r["moon_zenith"], r["moon_zenith"], r["phase_angle"], k)
            self.assertAlmostEqual(b, r["b_moon"], delta=t["tolerance"], msg=str(r))

    def test_moon_sensitivity_is_non_monotone_and_must_not_be_clamped(self):
        t = V["aerosol_moon_sensitivity"]
        for series in t["non_monotone_series"]:
            rows = sorted((r for r in t["rows"] if r["moon_zenith"] == series["moon_zenith"]
                           and r["phase_angle"] == series["phase_angle"]), key=lambda r: r["aod550"])
            values = [r["b_moon"] for r in rows]
            steps = [b - a for a, b in zip(values, values[1:])]
            self.assertTrue(any(d > 0 for d in steps), "b_moon should rise with AOD at first")
            self.assertTrue(any(d < 0 for d in steps), "b_moon should then fall with AOD")

    def test_aerosol_why(self):
        t = V["aerosol_why"]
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
        for c in V["aerosol_night_state"]["cases"]:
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
            self.assertIn(key, V)


DECISIONS = json.loads((Path(__file__).resolve().parent.parent / "docs" / "data" / "natural" / "natural-term-decisions.json").read_text())


class NaturalDecisionsTest(unittest.TestCase):
    """D-21 and D-38: the model carries exactly the terms docs/data/natural/natural-term-decisions.json adopts.
    A dropped term leaves only its switch-off constant, never a table, geometry or a placeholder."""

    def test_enable_flags_equal_the_decisions_file(self):
        e = DECISIONS["enable"]
        self.assertEqual(s.NATURAL_ENABLE_AIRGLOW, e["airglow"])
        self.assertEqual(s.NATURAL_ENABLE_ZODIACAL, e["zodiacal"])
        self.assertEqual(s.NATURAL_ENABLE_STARLIGHT, e["starlight"])
        c = V["natural_constants"]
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


class NaturalTermTest(unittest.TestCase):
    """Phase 14.1: the solar-cycle airglow term, a deviation from the 22.0 convention."""

    def test_constants(self):
        c = V["natural_constants"]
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
        t = V["natural_airglow"]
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
        t = V["natural_hours"]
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
        t = V["natural_hours"]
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
        c = next(c for c in V["natural_hours"]["window_cases"] if "equal-utility" in c["name"])
        self.assertEqual(c["best_window"], [0, 3])

    def test_a_flux_moves_the_state_at_a_ladder_edge(self):
        base = next(c for c in V["natural_hours"]["cases"] if c["name"] == "zone 1, natural 1.0")
        high = next(c for c in V["natural_hours"]["cases"] if "200 sfu: the state is worse" in c["name"])
        self.assertEqual(base["r_art"], high["r_art"])
        self.assertNotEqual(base["expected"]["state"], high["expected"]["state"])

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

    def test_natural_why(self):
        t = V["natural_why"]
        for c in t["cases"]:
            w = s.why(c["cloud"], c["r_art"], c["r_eff"], c["aerosol_loss"], c["r_eq"], c["natural"])
            self.assertEqual(w["primary"], c["primary"], c["name"])
            self.assertAlmostEqual(w["light_loss"], c["light_loss"], delta=t["tolerance"], msg=c["name"])
            self.assertAlmostEqual(w["moon_loss"], c["moon_loss"], delta=t["tolerance"], msg=c["name"])
            self.assertAlmostEqual(w["haze_loss"], c["haze_loss"], delta=t["tolerance"], msg=c["name"])

    def test_the_new_keys_do_not_disturb_the_old_ones(self):
        for key in ("natural_constants", "natural_airglow", "natural_hours", "natural_why", "aerosol_hours", "why"):
            self.assertIn(key, V)


if __name__ == "__main__":
    unittest.main(verbosity=2)
