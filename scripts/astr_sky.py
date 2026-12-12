"""Astr sky synthesis v1.0 reference implementation.

Spec: docs/astr_sky_synthesis.md. Test vectors: test/fixtures/astr_sky_model.vectors.json.
The Dart implementation (lib/core/utils/astr_sky_model.dart) must give the same results.

Calibration (2026-12-13, docs/astr_sky_synthesis.md section 2 and 8): two constants fixed in advance in
docs/data/verdict/offset-confirmation-prereg.json are applied behind one switch, CALIBRATION_ENABLED. It is a
calibration to Globe at Night reports, not a physical explanation. The SQM offset is a brightness factor G on the TOTAL
brightness: sqm_effective subtracts it once (callers pass raw ratios), and the ratios the six states are chosen from
become r_art = G (n + r) - n and r_eq = G (n + r + b) - 1 (calibrated_ratios). The chart offset moves only the reported
limiting magnitude, the usable cutoff and the star-count utility; it is never an input to r_art, b_moon, r_eq or any
state. State thresholds, zone edges, cloud thresholds and the stored zone are not changed. With the switch off every
offset is 0 and G is 1 and the results are bit for bit the earlier ones (test/fixtures/astr_sky_model.uncalibrated.
vectors.json). Research scripts that need the uncalibrated model run it with
verdict_check.constants({"CALIBRATION_ENABLED": False}); see scripts/calibration_research_note.md.

Everything is expressed in natural units: 1.0 is the natural zenith sky brightness, the 22.0 mag/arcsec^2
convention.
  r       artificial brightness / natural brightness (the Astr zone quantity, see astr_zone.py)
  b_moon  scattered moonlight / natural brightness
  natural the natural term n: a deviation from the 22.0 convention (Phase 14.1), 1.0 when nothing is known
  total   natural + r + b_moon
(The hour dict keys r_art and b_moon carry the calibrated ratios; sqm_effective takes the raw ones.)
The natural term replaces the constant 1.0, it is never added on top of it, so the average natural sky is not
counted twice. Omitting it (natural=1.0) gives exactly the earlier results.

Aerosols (proposal, see the spec): an hour may carry aerosol_loss, the limiting-magnitude loss from aerosol
optical depth above AOD_REFERENCE. It lowers nelm only; the sky brightness (sqm) is never dimmed by extinction.
Each hour dict therefore has these extra keys:
  aerosol_loss  limiting-magnitude loss in mag (0 when there is none)
  r_eq          transparency-equivalent total ratio: what r_art + b_moon would have to be for the sky to give this
                nelm. Equal to r_art + b_moon exactly when aerosol_loss is 0. Bookkeeping, not light.
nelm already includes aerosol_loss.
"""

import math

from astr_zone import REFERENCE_SQM, nelm_from_sqm, ratio_from_sqm, sqm_from_ratio, zone_from_ratio

# --- Hourly rules (proposals, see the spec) ---
CLOUD_USABLE_MAX = 0.70
CLOUD_MILKY_WAY_MAX = 0.30
CLOUD_STARRY_MAX = 0.50
NELM_USABLE_MIN = 3.5
MIN_WINDOW_HOURS = 2
WINDOW_SHARE_MIN = 0.618       # share of the dark hours a best window must cover to speak for the night (golden major, proposal)
LOSS_NOTICEABLE_MAG = 0.25     # limiting-magnitude loss below which a cause is not worth naming
STAR_COUNT_SLOPE = 0.48        # d log10 N / d m, from commonly cited all-sky counts (unverified)
SUN_ALTITUDE_DARK = -18.0      # degrees, astronomical night

# --- Aerosols (AOD at 550 nm) ---
AOD_REFERENCE = 0.05           # proposal: clean-air reference atmosphere and the missing-data default; not a typical value
AOD_TESTED_MAX = 0.5           # proposal (unverified): above this the Krisciunas-Schaefer fit and the haze response are not trusted

# --- Extinction (k_V in mag per airmass) ---
RAYLEIGH_K_SEA_LEVEL = 0.1057  # 1.0857 * 0.0973 (unverified individually)
OZONE_K = 0.016                # (unverified individually)
TAU_TO_K = 1.0857              # 2.5 log10(e)

# --- Natural sky (Phase 14.1): the solar-cycle airglow deviation ---
# delta_airglow = 10^(0.4 * gamma * (F30 - F_REF)) - 1, where F30 is the trailing 30-day mean of NOAA's 10.7 cm
# solar flux (the input Patat 2008 found correlates best). It is 0 at F_REF, so the term only deviates from the
# 22.0 convention. Patat 2008 (A&A 481, 575) Table 4 gives 0.0017 mag per sfu, Noll 2012 (A&A 543, A92) Table 5
# gives 0.0044; the central value below is a proposal between them, plus or minus 40 percent.
GAMMA_MAG_PER_SFU = 0.0028     # mag per sfu (unverified) central of Patat 0.0017 and Noll 0.0044
F_REF = 129.0                  # sfu, mean of cycles 19-23 (Noll 2012) (unverified)
NATURAL_MIN = 0.5              # the natural term never drops below half the convention (proposal)
NATURAL_ENABLE_AIRGLOW = True  # switch-off constant for the adoption rule: False makes delta_airglow 0
# Zodiacal light and integrated starlight (Leinert et al. 1998) are dropped under D-21: docs/data/natural/
# natural-term-decisions.json records "no lawful table", so the model carries these two switch-off constants and no
# table, geometry or placeholder for them. They are asserted equal to that decisions file by the tests.
NATURAL_ENABLE_ZODIACAL = False
NATURAL_ENABLE_STARLIGHT = False

# --- Calibration (2026-12-13): a calibration to observer reports, not a physical explanation ---
# The two offsets are exactly the constants frozen in docs/data/verdict/offset-confirmation-prereg.json (key
# frozenConstants; evidence in docs/offset_confirmation.md and docs/verdict_bias_diagnostic.md, limits there too).
# The switch and both constants are pinned to docs/data/verdict/calibration-decisions.json by the tests, the way the
# NATURAL_ENABLE_* switches are pinned to docs/data/natural/natural-term-decisions.json.
CALIBRATION_ENABLED = True     # switch: False makes every offset 0 and G 1, so the model is the uncalibrated one exactly
SQM_OFFSET_MAG = 0.3104864043054718     # mag/arcsec^2, subtracted from SQM_eff; brightness factor G on the total
CHART_OFFSET_MAG = -0.21063229299089667  # mag, added to the REPORTED limiting magnitude only (readout, cutoff, utility)

STATES = ("milkyWayVisible", "starrySkies", "planetsVisible", "fewStars", "cloudy", "tooMuchLight")


def pressure_ratio(elevation_m):
    """Station pressure over sea-level pressure, international standard atmosphere (valid below 11 km)."""
    return (1.0 - 2.25577e-5 * elevation_m) ** 5.25588


def extinction_k_v(aod550=0.0, elevation_m=0.0):
    """V-band extinction coefficient: Rayleigh scaled by pressure, ozone, and aerosol optical depth."""
    return RAYLEIGH_K_SEA_LEVEL * pressure_ratio(elevation_m) + OZONE_K + TAU_TO_K * max(aod550, 0.0)


def scattering_airmass(zenith_deg):
    """Krisciunas & Schaefer (1991) eq. 3."""
    s = math.sin(math.radians(zenith_deg))
    return (1.0 - 0.96 * s * s) ** -0.5


def phase_angle_from_illumination(illumination):
    """Moon phase angle in degrees (0 = full, 180 = new) from the illuminated fraction 0..1."""
    return math.degrees(math.acos(max(-1.0, min(1.0, 2.0 * illumination - 1.0))))


def moon_brightness_v(obs_zenith_deg, moon_zenith_deg, separation_deg, phase_angle_deg, k_v):
    """Scattered moonlight in V mag/arcsec^2 (Krisciunas & Schaefer 1991). math.inf when the moon is down."""
    if moon_zenith_deg >= 90.0:
        return math.inf
    alpha = abs(phase_angle_deg)
    m = -12.73 + 0.026 * alpha + 4e-9 * alpha ** 4                                     # eq. 9
    i_star = 10.0 ** (-0.4 * (m + 16.57))                                              # eq. 8
    rho = separation_deg
    f = 10.0 ** 5.36 * (1.06 + math.cos(math.radians(rho)) ** 2) + 10.0 ** (6.15 - rho / 40.0)  # eq. 21
    x_obs = scattering_airmass(obs_zenith_deg)
    x_moon = scattering_airmass(moon_zenith_deg)
    b_nl = f * i_star * 10.0 ** (-0.4 * k_v * x_moon) * (1.0 - 10.0 ** (-0.4 * k_v * x_obs))  # nanoLamberts
    return (20.7233 - math.log(b_nl / 34.08)) / 0.92104                                # Garstang 1986 eq. 19


def moon_ratio(obs_zenith_deg, moon_zenith_deg, separation_deg, phase_angle_deg, k_v):
    """Scattered moonlight in natural units (0 when the moon is below the horizon)."""
    v = moon_brightness_v(obs_zenith_deg, moon_zenith_deg, separation_deg, phase_angle_deg, k_v)
    if math.isinf(v):
        return 0.0
    return 10.0 ** (0.4 * (REFERENCE_SQM - v))


def angular_separation_deg(alt1_deg, az1_deg, alt2_deg, az2_deg):
    """Angle between two directions given as altitude and azimuth in degrees."""
    a1, a2 = math.radians(alt1_deg), math.radians(alt2_deg)
    d_az = math.radians(az1_deg - az2_deg)
    c = math.sin(a1) * math.sin(a2) + math.cos(a1) * math.cos(a2) * math.cos(d_az)
    return math.degrees(math.acos(max(-1.0, min(1.0, c))))


def delta_airglow(f30):
    """Solar-cycle airglow deviation from the 22.0 convention: 10^(0.4 * gamma * (F30 - F_REF)) - 1. 0 at F_REF."""
    if not NATURAL_ENABLE_AIRGLOW:
        return 0.0
    return 10.0 ** (0.4 * GAMMA_MAG_PER_SFU * (f30 - F_REF)) - 1.0


def natural_term(f30=None):
    """The natural term n = max(NATURAL_MIN, 1 + delta_airglow). A missing or non-finite flux is the reference
    (F_REF), never zero flux, and gives exactly 1.0."""
    if f30 is None or not math.isfinite(f30):
        return 1.0
    return max(NATURAL_MIN, 1.0 + delta_airglow(f30))


def sqm_brightness_factor():
    """G = 10^(0.4 * SQM_OFFSET_MAG): the SQM offset as a brightness factor on the total, 1.0 when the switch is off."""
    if not CALIBRATION_ENABLED:
        return 1.0
    return 10.0 ** (0.4 * SQM_OFFSET_MAG)


def calibrated_ratios(r_art, b_moon, natural=1.0):
    """(r_art, b_moon) the six states are chosen from: (G (n + r) - n, G b), unchanged when the switch is off."""
    if not CALIBRATION_ENABLED:
        return r_art, b_moon
    g = sqm_brightness_factor()
    return g * (natural + r_art) - natural, g * b_moon


def _sqm_without_offset(r_art, b_moon=0.0, b_twilight=0.0, natural=1.0):
    """Sky brightness of a total in natural units, with no calibration offset: for ratios that are already calibrated."""
    return REFERENCE_SQM - 2.5 * math.log10(natural + max(r_art, 0.0) + max(b_moon, 0.0) + max(b_twilight, 0.0))


def sqm_effective(r_art, b_moon=0.0, b_twilight=0.0, natural=1.0):
    """Effective sky brightness in mag/arcsec^2: natural + artificial + moon + twilight, in natural units, less the
    calibration SQM offset (once). Callers pass RAW ratios."""
    sqm = _sqm_without_offset(r_art, b_moon, b_twilight, natural)
    if not CALIBRATION_ENABLED:
        return sqm
    return sqm - SQM_OFFSET_MAG


def aerosol_loss_mag(aod550):
    """Limiting-magnitude loss at the zenith from aerosol above AOD_REFERENCE: TAU_TO_K * (AOD - ref), 0 below it."""
    return TAU_TO_K * max(aod550 - AOD_REFERENCE, 0.0)


def sqm_from_nelm(nelm):
    """Exact inverse of nelm_from_sqm: the sky brightness whose limiting magnitude is nelm."""
    return 5.0 * (4.316 - math.log10(10.0 ** ((7.93 - nelm) / 5.0) - 1.0))


def aerosol_in_tested_range(aod550):
    """True when AOD is at or below AOD_TESTED_MAX (flagged, never clamped)."""
    return aod550 <= AOD_TESTED_MAX


def relative_star_count(nelm):
    """Number of naked-eye stars relative to a natural sky (NELM at 22.0 mag/arcsec^2)."""
    return 10.0 ** (STAR_COUNT_SLOPE * (nelm - nelm_from_sqm(REFERENCE_SQM)))


def hour_quality(dark, cloud, r_art, b_moon, aerosol_loss=0.0, natural=1.0):
    """Per-hour values from RAW ratios. cloud is a fraction 0..1. aerosol_loss (mag) is taken off nelm only. natural
    is the natural term n (1.0 is the convention). Returns a dict.

    With the calibration on: sqm carries the SQM offset (applied once, to the raw ratios); the keys r_art and b_moon
    carry the calibrated ratios the states are chosen from; nelm is the REPORTED limiting magnitude, the haze-reduced
    value plus CHART_OFFSET_MAG, and usable and utility read it. r_eq never uses the chart-shifted value, so no state
    depends on the chart offset."""
    sqm = sqm_effective(r_art, b_moon, natural=natural)
    nelm_sqm = nelm_from_sqm(sqm) - aerosol_loss        # the limiting magnitude the state ladder is consistent with
    nelm = nelm_sqm + CHART_OFFSET_MAG if CALIBRATION_ENABLED else nelm_sqm   # reported scale: readout, cutoff, utility
    usable = bool(dark) and cloud <= CLOUD_USABLE_MAX and nelm >= NELM_USABLE_MIN
    utility = (1.0 - cloud) * relative_star_count(nelm) if usable else 0.0
    r_art, b_moon = calibrated_ratios(r_art, b_moon, natural)
    # r_eq carries the natural deviation (natural - 1), which is 0.0 exactly at the convention; with an aerosol
    # loss it already does, through sqm. It is built from nelm_sqm, never from the chart-shifted nelm.
    r_eq = (max(0.0, r_art + b_moon + (natural - 1.0)) if aerosol_loss == 0.0
            else ratio_from_sqm(sqm_from_nelm(nelm_sqm)))
    return {"dark": bool(dark), "cloud": cloud, "r_art": r_art, "b_moon": b_moon,
            "sqm": sqm, "nelm": nelm, "usable": usable, "utility": utility,
            "aerosol_loss": aerosol_loss, "r_eq": r_eq, "natural": natural}


def best_window(hours, min_hours=MIN_WINDOW_HOURS):
    """Contiguous run of usable hours with the greatest summed utility, as (start, end_exclusive) or None.

    Each sample stands for one hour. Ties go to the earlier window.
    """
    best, best_u = None, 0.0
    i = 0
    n = len(hours)
    while i < n:
        if not hours[i]["usable"]:
            i += 1
            continue
        j = i
        total = 0.0
        while j < n and hours[j]["usable"]:
            total += hours[j]["utility"]
            j += 1
        if j - i >= min_hours and total > best_u:
            best, best_u = (i, j), total
        i = j
    return best


def sky_state(cloud, r_art, r_eff):
    """One of the six sky states from the cloud fraction, the artificial ratio and artificial + moon ratio."""
    if cloud > CLOUD_USABLE_MAX:
        return "cloudy"
    base_zone = zone_from_ratio(r_art)
    z = zone_from_ratio(r_eff)
    if z == 9 and base_zone < 9:
        z = 8                      # the moon can make the sky poor but never "too much light"
    if z == 9:
        return "tooMuchLight"
    if z == 8:
        state = "fewStars"
    elif z >= 6:
        state = "planetsVisible"
    elif z >= 4:
        state = "starrySkies"
    else:
        state = "milkyWayVisible"
    if state == "milkyWayVisible" and cloud > CLOUD_MILKY_WAY_MAX:
        state = "starrySkies"
    if state == "starrySkies" and cloud > CLOUD_STARRY_MAX:
        state = "planetsVisible"
    return state


def window_state(hours, window):
    """Sky state for a window: mean cloud, and mean transparency-equivalent total ratio r_eq (so a moon hour counts
    in luminance and a hazy hour counts as the equivalent brighter sky)."""
    start, end = window
    span = hours[start:end]
    cloud = sum(h["cloud"] for h in span) / len(span)
    r_art = sum(h["r_art"] for h in span) / len(span)
    r_eff = sum(h["r_eq"] for h in span) / len(span)
    return sky_state(cloud, r_art, r_eff)


def moon_hours(dark_flags, moon_altitudes):
    """(dark hours with the moon up, dark hours with the moon down). Inputs are per-hour samples."""
    up = sum(1 for d, a in zip(dark_flags, moon_altitudes) if d and a > 0.0)
    down = sum(1 for d, a in zip(dark_flags, moon_altitudes) if d and a <= 0.0)
    return up, down


def night_state(hours):
    """(state, window) for a night of hourly samples, or None when there is no astronomical night.

    The best window speaks for the night only when it covers at least WINDOW_SHARE_MIN of the dark
    hours. Otherwise (and when there is no window) the state comes from the mean over every dark hour
    and the window is None, so a cloudy night, a city sky or a short good stretch still gets an honest state.
    """
    dark = [h for h in hours if h["dark"]]
    if not dark:
        return None
    window = best_window(hours)
    if window is not None and (window[1] - window[0]) / len(dark) >= WINDOW_SHARE_MIN:
        return window_state(hours, window), window
    cloud = sum(h["cloud"] for h in dark) / len(dark)
    r_art = sum(h["r_art"] for h in dark) / len(dark)
    r_eff = sum(h["r_eq"] for h in dark) / len(dark)
    return sky_state(cloud, r_art, r_eff), None


def instant_state(hour):
    """State for the 'right now' chip. None when the Sun is not below -18 degrees (day or twilight)."""
    if not hour["dark"]:
        return None
    return sky_state(hour["cloud"], hour["r_art"], hour["r_eq"])


def why(cloud, r_art, r_eff, aerosol_loss=0.0, r_eq=None, natural=1.0):
    """What limits the sky: a dict with primary ('cloud', 'haze', 'moon', 'light' or 'none') and the losses.

    light_loss, moon_loss and haze_loss are limiting-magnitude losses in magnitudes: light pollution against a
    natural sky, the moon on top of the artificial sky, and aerosol above AOD_REFERENCE (aerosol_loss).
    Cloud is named when it makes the state cloudy or caps it, then haze (a loss of at least LOSS_NOTICEABLE_MAG
    that is larger than both the moon and light losses), then moon, then light.
    The state is evaluated with r_eq when given (transparency-equivalent ratio), else r_eff.
    natural is the natural term of the hours: the three losses are measured against that natural sky.
    The ratios are an hour's (or a mean of hours') already calibrated ratios, so the losses are measured without the
    SQM offset: it is never subtracted a second time.
    """
    r_state = r_eff if r_eq is None else r_eq
    state = sky_state(cloud, r_art, r_state)
    capped = state == "cloudy" or state != sky_state(0.0, r_art, r_state)
    nelm_natural = nelm_from_sqm(_sqm_without_offset(0.0, natural=natural))
    nelm_art = nelm_from_sqm(_sqm_without_offset(r_art, natural=natural))
    nelm_all = nelm_from_sqm(_sqm_without_offset(r_eff, natural=natural))
    light_loss = nelm_natural - nelm_art
    moon_loss = nelm_art - nelm_all
    haze_loss = aerosol_loss
    if capped:
        primary = "cloud"
    elif haze_loss >= LOSS_NOTICEABLE_MAG and haze_loss > moon_loss and haze_loss > light_loss:
        primary = "haze"
    elif moon_loss >= LOSS_NOTICEABLE_MAG and moon_loss > light_loss:
        primary = "moon"
    elif light_loss >= LOSS_NOTICEABLE_MAG:
        primary = "light"
    else:
        primary = "none"
    return {"primary": primary, "light_loss": light_loss, "moon_loss": moon_loss, "haze_loss": haze_loss}
