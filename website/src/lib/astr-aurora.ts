/**
 * Astr aurora eligibility, chance and viewing notes from docs/astr_aurora_chance.md.
 * Shared vectors keep this port aligned with scripts/astr_aurora.py and
 * lib/core/utils/astr_aurora_model.dart.
 */

// IGRF-14 degree 1 Gauss coefficients in nT at epoch 2025.0.
export const DIPOLE_G10 = -29350;
export const DIPOLE_G11 = -1410.3;
export const DIPOLE_H11 = 4545.5;

const radians = (degrees: number): number => degrees * (Math.PI / 180);
const degrees = (radians: number): number => (radians * 180) / Math.PI;

export const DIPOLE_B0 = Math.hypot(DIPOLE_G10, DIPOLE_G11, DIPOLE_H11);
export const DIPOLE_POLE_LAT_DEG = degrees(Math.asin(-DIPOLE_G10 / DIPOLE_B0));
export const DIPOLE_POLE_LON_DEG = degrees(Math.atan2(DIPOLE_H11, DIPOLE_G11)) + 180;

/** Proposed threshold based on NOAA's G4 scale, inclusive in both hemispheres. */
export const ELIGIBLE_MIN_DEG = 45;

// Kp thresholds from docs/data/aurora/kp-latitude-reference.json.
const KP_NEED_MIN_DEG = 40;
const KP_NEED_NOAA_MAX_DEG = 55;
const KP_NEED_NOAA_INTERCEPT_DEG = 85;
const KP_NEED_SLOPE_DEG = 5;
// Carbary (2005), Table 1, magnetic midnight, equatorward fit.
const KP_NEED_RAMP_ZERO_LAT_DEG = 67.22;
const KP_NEED_RAMP_DEG_PER_KP = 1.89;
const KP_NEED_RAMP_CAP = 6;
const KP_NEED_ZERO_DEG = 66; // Astr quiet-zone proposal.

// Unverified proposals for the chance bands and viewing notes.
const LEVEL_LIKELY_MIN = 2;
const LEVEL_POSSIBLE_MIN = 0;
const LEVEL_UNLIKELY_MIN = -1;
const BLOCKER_DAYLIGHT_SUN_ALTITUDE_DEG = -12;
const BLOCKER_CLOUD_MAX_FRACTION = 0.70;
const BLOCKER_MOON_MIN_ALTITUDE_DEG = 0;
const BLOCKER_MOON_MIN_ILLUMINATION = 0.5;
const BLOCKER_ZONE_MIN = 7;

const KP_BIN_SECONDS = 10800;

export type AuroraLevel = "likely" | "possible" | "unlikely" | "veryUnlikely";
export type AuroraBlocker = "none" | "daylight" | "cloud" | "moon" | "zone";

export type AuroraViewing = Readonly<{
  sunAltitudeDeg?: number | null;
  cloudFraction?: number | null;
  moonAltitudeDeg?: number | null;
  moonIllumination?: number | null;
  zone?: number | null;
}>;

export type AuroraAssessment = Readonly<{
  level: AuroraLevel;
  blocker: AuroraBlocker;
  kNeed: number;
  dipoleLatitude: number;
}>;

/** Centred-dipole geomagnetic latitude in degrees, or NaN for invalid coordinates. */
export function dipoleLatitudeDeg(latitude: number, longitude: number): number {
  if (!(Math.abs(latitude) <= 90) || !Number.isFinite(longitude)) return Number.NaN;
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

/** The Kp threshold for absolute dipole latitude in degrees. */
export function kNeed(phi: number): number | null {
  const latitude = Math.abs(phi);
  if (!Number.isFinite(latitude) || latitude < KP_NEED_MIN_DEG) return null;
  if (latitude <= KP_NEED_NOAA_MAX_DEG) {
    return (KP_NEED_NOAA_INTERCEPT_DEG - latitude) / KP_NEED_SLOPE_DEG;
  }
  if (latitude < KP_NEED_ZERO_DEG) {
    return Math.min(KP_NEED_RAMP_CAP, (KP_NEED_RAMP_ZERO_LAT_DEG - latitude) / KP_NEED_RAMP_DEG_PER_KP);
  }
  return 0;
}

function levelForMargin(margin: number): AuroraLevel {
  if (margin >= LEVEL_LIKELY_MIN) return "likely";
  if (margin >= LEVEL_POSSIBLE_MIN) return "possible";
  if (margin >= LEVEL_UNLIKELY_MIN) return "unlikely";
  return "veryUnlikely";
}

/** The proposed chance word from Kp in thirds and dipole latitude. */
export function chanceLevel(kp: number, phi: number): AuroraLevel | null {
  const threshold = kNeed(phi);
  if (threshold === null || !(kp >= 0 && kp <= 9)) return null;
  return levelForMargin(kp - threshold);
}

/** The first applicable viewing note. Unusable inputs contribute no note. */
export function blocker({
  sunAltitudeDeg, cloudFraction, moonAltitudeDeg, moonIllumination, zone,
}: AuroraViewing = {}): AuroraBlocker {
  if (sunAltitudeDeg != null && sunAltitudeDeg > BLOCKER_DAYLIGHT_SUN_ALTITUDE_DEG && sunAltitudeDeg <= 90) {
    return "daylight";
  }
  if (cloudFraction != null && cloudFraction > BLOCKER_CLOUD_MAX_FRACTION && cloudFraction <= 1) return "cloud";
  if (
    moonAltitudeDeg != null && moonAltitudeDeg > BLOCKER_MOON_MIN_ALTITUDE_DEG && moonAltitudeDeg <= 90 &&
    moonIllumination != null && moonIllumination >= BLOCKER_MOON_MIN_ILLUMINATION && moonIllumination <= 1
  ) {
    return "moon";
  }
  if (zone != null && zone >= BLOCKER_ZONE_MIN && zone <= 9 && Number.isInteger(zone)) return "zone";
  return "none";
}

/** Assess an eligible place using one Kp bin and optional viewing conditions. */
export function assess(kp: number, latitude: number, longitude: number, viewing?: AuroraViewing): AuroraAssessment | null {
  if (!(kp >= 0 && kp <= 9)) return null;
  const dipoleLatitude = dipoleLatitudeDeg(latitude, longitude);
  if (!eligibleDipoleLatitude(dipoleLatitude)) return null;
  const threshold = kNeed(dipoleLatitude);
  if (threshold === null) return null;
  return {
    level: levelForMargin(kp - threshold),
    blocker: blocker(viewing),
    kNeed: threshold,
    dipoleLatitude,
  };
}

/** Start of the containing three-hour UTC bin, in Unix seconds. */
export function kpBinStartEpoch(epochSeconds: number): number {
  return Math.floor(epochSeconds / KP_BIN_SECONDS) * KP_BIN_SECONDS;
}

/** Round half up for display. Pass the original Kp to the chance calculation. */
export function kpDisplay(kp: number): number {
  return Math.floor(kp + 0.5);
}
