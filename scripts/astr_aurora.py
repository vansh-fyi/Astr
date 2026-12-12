"""Astr aurora eligibility, chance and viewing notes (Phase 14.1).

Spec: docs/astr_aurora_chance.md. Test vectors: test/fixtures/astr_aurora.vectors.json.
The Dart implementation (lib/core/utils/astr_aurora_model.dart) and the TypeScript port
(website/src/lib/astr-aurora.ts) must give the same results.

The row exists if and only if the absolute centred-dipole geomagnetic latitude of the selected place is at least
ELIGIBLE_MIN_DEG. That is a pure function of latitude and longitude: no fetch, date, hour or forecast takes part,
and the latitude is never rounded. This module deliberately does not import the sky model (D-34): aurora never
reaches the verdict or the best window.
"""

import math

# --- Centred dipole of IGRF-14, degree 1 Gauss coefficients, epoch 2025.0 (nT) ---
G10 = -29350.0                 # nT, IGRF-14 epoch 2025.0
G11 = -1410.3                  # nT, IGRF-14 epoch 2025.0
H11 = 4545.5                   # nT, IGRF-14 epoch 2025.0
B0 = math.sqrt(G10 ** 2 + G11 ** 2 + H11 ** 2)                  # nT, derived, epoch 2025.0
POLE_LAT_DEG = math.degrees(math.asin(-G10 / B0))               # degrees north, derived, epoch 2025.0 (80.789)
POLE_LON_DEG = math.degrees(math.atan2(H11, G11)) + 180.0       # degrees east, derived, epoch 2025.0 (287.237)

# --- Eligibility ---
ELIGIBLE_MIN_DEG = 45.0        # proposal (NOAA G4, "typically 45 deg geomagnetic lat.", 60 days per cycle); inclusive

# --- Kp needed (docs/data/aurora/kp-latitude-reference.json) ---
KP_NEED_MIN_DEG = 40.0
KP_NEED_NOAA_MAX_DEG = 55.0
KP_NEED_NOAA_INTERCEPT_DEG = 85.0
KP_NEED_SLOPE_DEG = 5.0
# Carbary (2005), Table 1, magnetic midnight, equatorward fit.
KP_NEED_RAMP_ZERO_LAT_DEG = 67.22
KP_NEED_RAMP_DEG_PER_KP = 1.89
KP_NEED_RAMP_CAP = 6.0        # Astr's splice to NOAA at 55 degrees
KP_NEED_ZERO_DEG = 66.0       # Astr quiet-zone proposal, inclusive

# --- Unverified proposals for the chance bands and viewing notes ---
LEVEL_LIKELY_MIN = 2.0
LEVEL_POSSIBLE_MIN = 0.0
LEVEL_UNLIKELY_MIN = -1.0
BLOCKER_DAYLIGHT_SUN_ALTITUDE_DEG = -12.0   # strictly above
BLOCKER_CLOUD_MAX_FRACTION = 0.70          # strictly above
BLOCKER_MOON_MIN_ALTITUDE_DEG = 0.0        # strictly above
BLOCKER_MOON_MIN_ILLUMINATION = 0.5        # inclusive
BLOCKER_ZONE_MIN = 7                      # inclusive

KP_BIN_SECONDS = 10800        # NOAA 3-hour UTC bins


def dipole_latitude_deg(lat, lon):
    """Centred-dipole geomagnetic latitude in degrees of a place given in geographic degrees. Not rounded."""
    p = math.radians(POLE_LAT_DEG)
    s = (math.sin(math.radians(lat)) * math.sin(p)
         + math.cos(math.radians(lat)) * math.cos(p) * math.cos(math.radians(lon - POLE_LON_DEG)))
    return math.degrees(math.asin(max(-1.0, min(1.0, s))))


def eligible_dipole_latitude(phi_deg):
    """Whether a geomagnetic latitude is eligible: inclusive at ELIGIBLE_MIN_DEG, either hemisphere."""
    return abs(phi_deg) >= ELIGIBLE_MIN_DEG


def eligible(lat, lon):
    """Whether the aurora row exists for the place."""
    return eligible_dipole_latitude(dipole_latitude_deg(lat, lon))


def k_need(phi):
    """Kp threshold for absolute dipole latitude in degrees, undefined below 40 degrees."""
    latitude = abs(phi)
    if not math.isfinite(latitude) or latitude < KP_NEED_MIN_DEG:
        return None
    if latitude <= KP_NEED_NOAA_MAX_DEG:
        return (KP_NEED_NOAA_INTERCEPT_DEG - latitude) / KP_NEED_SLOPE_DEG
    if latitude < KP_NEED_ZERO_DEG:
        return min(KP_NEED_RAMP_CAP, (KP_NEED_RAMP_ZERO_LAT_DEG - latitude) / KP_NEED_RAMP_DEG_PER_KP)
    return 0.0


def _level_for_margin(margin):
    if margin >= LEVEL_LIKELY_MIN:
        return "likely"
    if margin >= LEVEL_POSSIBLE_MIN:
        return "possible"
    if margin >= LEVEL_UNLIKELY_MIN:
        return "unlikely"
    return "veryUnlikely"


def chance_level(kp, phi):
    """Proposed chance word from Kp in thirds and dipole latitude."""
    threshold = k_need(phi)
    if threshold is None or not 0 <= kp <= 9:
        return None
    return _level_for_margin(kp - threshold)


def _in_range(value, low, high):
    return value is not None and low <= value <= high


def blocker(sun_altitude_deg=None, cloud_fraction=None, moon_altitude_deg=None, moon_illumination=None, zone=None):
    """Return the first applicable viewing note. Unusable inputs contribute no note."""
    if _in_range(sun_altitude_deg, -90, 90) and sun_altitude_deg > BLOCKER_DAYLIGHT_SUN_ALTITUDE_DEG:
        return "daylight"
    if _in_range(cloud_fraction, 0, 1) and cloud_fraction > BLOCKER_CLOUD_MAX_FRACTION:
        return "cloud"
    if (_in_range(moon_altitude_deg, -90, 90) and moon_altitude_deg > BLOCKER_MOON_MIN_ALTITUDE_DEG
            and _in_range(moon_illumination, BLOCKER_MOON_MIN_ILLUMINATION, 1)):
        return "moon"
    if _in_range(zone, BLOCKER_ZONE_MIN, 9) and zone % 1 == 0:
        return "zone"
    return "none"


def assess(kp, lat, lon, sun_altitude_deg=None, cloud_fraction=None, moon_altitude_deg=None, moon_illumination=None,
           zone=None):
    """Assess an eligible place using one Kp bin and optional, separate viewing conditions."""
    if not -90 <= lat <= 90 or not math.isfinite(lon) or not 0 <= kp <= 9:
        return None
    phi = dipole_latitude_deg(lat, lon)
    if not eligible_dipole_latitude(phi):
        return None
    threshold = k_need(phi)
    return {
        "level": _level_for_margin(kp - threshold),
        "blocker": blocker(sun_altitude_deg, cloud_fraction, moon_altitude_deg, moon_illumination, zone),
        "k_need": threshold,
        "dipole_latitude": phi,
    }


def kp_bin_start_epoch(epoch_seconds):
    """The start of the containing three-hour UTC bin, in Unix seconds."""
    return math.floor(epoch_seconds / KP_BIN_SECONDS) * KP_BIN_SECONDS


def kp_display(kp):
    """Round half up for display. Pass the original Kp to the chance calculation."""
    return math.floor(kp + 0.5)
