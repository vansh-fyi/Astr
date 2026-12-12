"""Astr aurora chance, eligibility part: where the aurora row exists (Phase 14.1, D-40).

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
