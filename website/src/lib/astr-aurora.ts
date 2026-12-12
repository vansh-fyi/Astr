/**
 * Centred-dipole aurora eligibility from docs/astr_aurora_chance.md.
 * Shared vectors keep this port aligned with scripts/astr_aurora.py and
 * lib/core/utils/astr_aurora_model.dart.
 */

// IGRF-14 degree 1 Gauss coefficients in nT at epoch 2025.0.
export const DIPOLE_G10 = -29350;
export const DIPOLE_G11 = -1410.3;
export const DIPOLE_H11 = 4545.5;

const radians = (degrees: number): number => (degrees * Math.PI) / 180;
const degrees = (radians: number): number => (radians * 180) / Math.PI;

export const DIPOLE_B0 = Math.hypot(DIPOLE_G10, DIPOLE_G11, DIPOLE_H11);
export const DIPOLE_POLE_LAT_DEG = degrees(Math.asin(-DIPOLE_G10 / DIPOLE_B0));
export const DIPOLE_POLE_LON_DEG = degrees(Math.atan2(DIPOLE_H11, DIPOLE_G11)) + 180;

/** Proposed threshold based on NOAA's G4 scale, inclusive in both hemispheres. */
export const ELIGIBLE_MIN_DEG = 45;

/** Centred-dipole geomagnetic latitude for geographic coordinates in degrees. */
export function dipoleLatitudeDeg(latitude: number, longitude: number): number {
  const lat = radians(latitude);
  const pole = radians(DIPOLE_POLE_LAT_DEG);
  const sine =
    Math.sin(lat) * Math.sin(pole) +
    Math.cos(lat) * Math.cos(pole) * Math.cos(radians(longitude - DIPOLE_POLE_LON_DEG));
  return degrees(Math.asin(Math.max(-1, Math.min(1, sine))));
}

export function eligibleDipoleLatitude(latitude: number): boolean {
  return Math.abs(latitude) >= ELIGIBLE_MIN_DEG;
}

/** Whether the aurora row exists for the selected place. */
export function eligible(latitude: number, longitude: number): boolean {
  return eligibleDipoleLatitude(dipoleLatitudeDeg(latitude, longitude));
}
