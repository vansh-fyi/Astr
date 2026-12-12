/**
 * Astr sky synthesis v1.0, TypeScript port. It computes the tables and calculators on these pages.
 * The Python and Dart references are the implementations; all three are held to the same test vectors.
 */
import { REFERENCE_SQM, nelmFromSqm, ratioFromSqm, zoneFromRatio } from "./astr-zone";

export const CLOUD_USABLE_MAX = 0.7;
export const CLOUD_MILKY_WAY_MAX = 0.3;
export const CLOUD_STARRY_MAX = 0.5;
export const NELM_USABLE_MIN = 3.5;
export const MIN_WINDOW_HOURS = 2;
export const WINDOW_SHARE_MIN = 0.618;
export const LOSS_NOTICEABLE_MAG = 0.25;
export const STAR_COUNT_SLOPE = 0.48;
export const SUN_ALTITUDE_DARK = -18;

/** Proposal: the clean-air reference atmosphere and the missing-data default for AOD at 550 nm. Not a typical value. */
export const AOD_REFERENCE = 0.05;
/** Proposal, unverified: above this AOD the Krisciunas and Schaefer fit and the haze response are outside tested territory. */
export const AOD_TESTED_MAX = 0.5;

// Natural sky (Phase 14.1): the solar-cycle airglow deviation from the 22.0 convention,
// deltaAirglow = 10^(0.4 * gamma * (F30 - F_REF)) - 1, with F30 the trailing 30-day mean of NOAA's 10.7 cm flux.
// Patat 2008 (A&A 481, 575) Table 4 gives 0.0017 mag per sfu, Noll 2012 (A&A 543, A92) Table 5 gives 0.0044.
/** Proposal, unverified: airglow slope in mag per sfu, the central value between Patat 0.0017 and Noll 0.0044. */
export const GAMMA_MAG_PER_SFU = 0.0028;
/** Proposal, unverified: reference flux in sfu, the mean of cycles 19 to 23 (Noll 2012). The deviation is 0 here. */
export const F_REF = 129;
/** Proposal: the natural term never drops below half the convention. */
export const NATURAL_MIN = 0.5;
/** Switch-off constant for the adoption rule: false makes the airglow deviation 0. */
export const NATURAL_ENABLE_AIRGLOW = true;
/** Zodiacal light is dropped under D-21 (no lawful Leinert et al. 1998 table): only this constant exists, no table or geometry. */
export const NATURAL_ENABLE_ZODIACAL = false;
/** Integrated starlight is dropped under D-21 for the same reason. */
export const NATURAL_ENABLE_STARLIGHT = false;

const RAYLEIGH_K_SEA_LEVEL = 0.1057;
const OZONE_K = 0.016;
const TAU_TO_K = 1.0857;

export type SkyStateName = "milkyWayVisible" | "starrySkies" | "planetsVisible" | "fewStars" | "cloudy" | "tooMuchLight";

export const STATE_LABELS: Record<SkyStateName, string> = {
  milkyWayVisible: "Milky Way visible",
  starrySkies: "Starry sky",
  planetsVisible: "Planets visible",
  fewStars: "Few stars",
  cloudy: "Cloudy",
  tooMuchLight: "Too much light",
};

const rad = (d: number): number => (d * Math.PI) / 180;
const deg = (r: number): number => (r * 180) / Math.PI;

export const pressureRatio = (elevationM: number): number => (1 - 2.25577e-5 * elevationM) ** 5.25588;

export const extinctionKV = (aod550 = 0, elevationM = 0): number =>
  RAYLEIGH_K_SEA_LEVEL * pressureRatio(elevationM) + OZONE_K + TAU_TO_K * Math.max(aod550, 0);

export function scatteringAirmass(zenithDeg: number): number {
  const s = Math.sin(rad(zenithDeg));
  return (1 - 0.96 * s * s) ** -0.5;
}

export const phaseAngleFromIllumination = (illumination: number): number =>
  deg(Math.acos(Math.max(-1, Math.min(1, 2 * illumination - 1))));

export interface MoonGeometry {
  obsZenithDeg: number;
  moonZenithDeg: number;
  separationDeg: number;
  phaseAngleDeg: number;
  kV: number;
}

/** Krisciunas & Schaefer (1991) scattered moonlight in V mag/arcsec². Infinity when the moon is down. */
export function moonBrightnessV(g: MoonGeometry): number {
  if (g.moonZenithDeg >= 90) return Infinity;
  const alpha = Math.abs(g.phaseAngleDeg);
  const m = -12.73 + 0.026 * alpha + 4e-9 * alpha ** 4;
  const iStar = 10 ** (-0.4 * (m + 16.57));
  const f = 10 ** 5.36 * (1.06 + Math.cos(rad(g.separationDeg)) ** 2) + 10 ** (6.15 - g.separationDeg / 40);
  const xObs = scatteringAirmass(g.obsZenithDeg);
  const xMoon = scatteringAirmass(g.moonZenithDeg);
  const bNl = f * iStar * 10 ** (-0.4 * g.kV * xMoon) * (1 - 10 ** (-0.4 * g.kV * xObs));
  return (20.7233 - Math.log(bNl / 34.08)) / 0.92104;
}

export function moonRatio(g: MoonGeometry): number {
  const v = moonBrightnessV(g);
  return Number.isFinite(v) ? 10 ** (0.4 * (REFERENCE_SQM - v)) : 0;
}

export function angularSeparationDeg(alt1: number, az1: number, alt2: number, az2: number): number {
  const a1 = rad(alt1);
  const a2 = rad(alt2);
  const c = Math.sin(a1) * Math.sin(a2) + Math.cos(a1) * Math.cos(a2) * Math.cos(rad(az1 - az2));
  return deg(Math.acos(Math.max(-1, Math.min(1, c))));
}

/** Solar-cycle airglow deviation from the 22.0 convention. Exactly 0 at F_REF. */
export const deltaAirglow = (f30: number): number =>
  NATURAL_ENABLE_AIRGLOW ? 10 ** (0.4 * GAMMA_MAG_PER_SFU * (f30 - F_REF)) - 1 : 0;

/** The natural term n = max(NATURAL_MIN, 1 + deltaAirglow). A missing or non-finite flux is the reference, never zero flux: exactly 1. */
export const naturalTerm = (f30?: number | null): number =>
  f30 === undefined || f30 === null || !Number.isFinite(f30) ? 1 : Math.max(NATURAL_MIN, 1 + deltaAirglow(f30));

/** natural is the natural term; 1 is the convention and gives the earlier result exactly. */
export const sqmEffective = (rArt: number, bMoon = 0, bTwilight = 0, natural = 1): number =>
  REFERENCE_SQM - 2.5 * Math.log10(natural + Math.max(rArt, 0) + Math.max(bMoon, 0) + Math.max(bTwilight, 0));

/** Limiting-magnitude loss at the zenith from aerosol above AOD_REFERENCE: 1.0857 times the excess, 0 below it. */
export const aerosolLossMag = (aod550: number): number => TAU_TO_K * Math.max(aod550 - AOD_REFERENCE, 0);

/** Exact inverse of nelmFromSqm: the sky brightness whose limiting magnitude is nelm. */
export const sqmFromNelm = (nelm: number): number => 5 * (4.316 - Math.log10(10 ** ((7.93 - nelm) / 5) - 1));

/** True when AOD is at or below AOD_TESTED_MAX. Flagged, never clamped. */
export const aerosolInTestedRange = (aod550: number): boolean => aod550 <= AOD_TESTED_MAX;

export const relativeStarCount = (nelm: number): number =>
  10 ** (STAR_COUNT_SLOPE * (nelm - nelmFromSqm(REFERENCE_SQM)));

export interface SkyHour {
  dark: boolean;
  cloud: number;
  rArt: number;
  bMoon: number;
  sqm: number;
  /** Limiting magnitude, already including aerosolLoss. */
  nelm: number;
  usable: boolean;
  utility: number;
  /** Limiting-magnitude loss from aerosol above the reference, in mag. 0 when there is none. */
  aerosolLoss: number;
  /**
   * Transparency-equivalent total ratio. Equal to rArt + bMoon exactly when aerosolLoss is 0 and natural is 1; it also
   * carries the natural deviation natural - 1. Bookkeeping, not light.
   */
  rEq: number;
  /** The natural term of this hour: a deviation from the 22.0 convention, 1 when nothing is known. */
  natural: number;
}

/**
 * aerosolLoss (mag) is taken off the limiting magnitude only; the sky brightness is never dimmed by extinction.
 * natural is the natural term (see naturalTerm); 1 gives the earlier result bit for bit.
 */
export function hourQuality(dark: boolean, cloud: number, rArt: number, bMoon: number, aerosolLoss = 0, natural = 1): SkyHour {
  const sqm = sqmEffective(rArt, bMoon, 0, natural);
  const nelm = nelmFromSqm(sqm) - aerosolLoss;
  const usable = dark && cloud <= CLOUD_USABLE_MAX && nelm >= NELM_USABLE_MIN;
  const rEq = aerosolLoss === 0 ? Math.max(0, rArt + bMoon + (natural - 1)) : ratioFromSqm(sqmFromNelm(nelm));
  return { dark, cloud, rArt, bMoon, sqm, nelm, usable, utility: usable ? (1 - cloud) * relativeStarCount(nelm) : 0, aerosolLoss, rEq, natural };
}

export function bestWindow(hours: SkyHour[], minHours = MIN_WINDOW_HOURS): [number, number] | null {
  let best: [number, number] | null = null;
  let bestUtility = 0;
  let i = 0;
  while (i < hours.length) {
    if (!hours[i].usable) {
      i++;
      continue;
    }
    let j = i;
    let total = 0;
    while (j < hours.length && hours[j].usable) total += hours[j++].utility;
    if (j - i >= minHours && total > bestUtility) {
      best = [i, j];
      bestUtility = total;
    }
    i = j;
  }
  return best;
}

export function skyState(cloud: number, rArt: number, rEff: number): SkyStateName {
  if (cloud > CLOUD_USABLE_MAX) return "cloudy";
  const baseZone = zoneFromRatio(rArt);
  let z = zoneFromRatio(rEff);
  if (z === 9 && baseZone < 9) z = 8;
  if (z === 9) return "tooMuchLight";
  let state: SkyStateName = z === 8 ? "fewStars" : z >= 6 ? "planetsVisible" : z >= 4 ? "starrySkies" : "milkyWayVisible";
  if (state === "milkyWayVisible" && cloud > CLOUD_MILKY_WAY_MAX) state = "starrySkies";
  if (state === "starrySkies" && cloud > CLOUD_STARRY_MAX) state = "planetsVisible";
  return state;
}

const mean = (xs: number[]): number => xs.reduce((a, b) => a + b, 0) / xs.length;

export function nightState(hours: SkyHour[]): { state: SkyStateName; window: [number, number] | null } | null {
  const dark = hours.filter((h) => h.dark);
  if (dark.length === 0) return null;
  const best = bestWindow(hours);
  const window = best && (best[1] - best[0]) / dark.length >= WINDOW_SHARE_MIN ? best : null;
  const span = window ? hours.slice(window[0], window[1]) : dark;
  return {
    state: skyState(
      mean(span.map((h) => h.cloud)),
      mean(span.map((h) => h.rArt)),
      mean(span.map((h) => h.rEq)),
    ),
    window,
  };
}

export const instantState = (h: SkyHour): SkyStateName | null =>
  h.dark ? skyState(h.cloud, h.rArt, h.rEq) : null;

export type SkyCause = "cloud" | "haze" | "moon" | "light" | "none";

/**
 * What limits the sky. Cloud first (when it makes the state cloudy or caps it), then haze (a loss of at least
 * LOSS_NOTICEABLE_MAG that is larger than both the moon and light losses), then moon, then light.
 * The state is evaluated with rEq when given (transparency-equivalent ratio), else rEff.
 * natural is the natural term of the hours: the three losses are measured against that natural sky.
 */
export function why(
  cloud: number,
  rArt: number,
  rEff: number,
  aerosolLoss = 0,
  rEq?: number,
  natural = 1,
): { primary: SkyCause; lightLoss: number; moonLoss: number; hazeLoss: number } {
  const rState = rEq ?? rEff;
  const state = skyState(cloud, rArt, rState);
  const capped = state === "cloudy" || state !== skyState(0, rArt, rState);
  const nelmNatural = nelmFromSqm(sqmEffective(0, 0, 0, natural));
  const nelmArt = nelmFromSqm(sqmEffective(rArt, 0, 0, natural));
  const nelmAll = nelmFromSqm(sqmEffective(rEff, 0, 0, natural));
  const lightLoss = nelmNatural - nelmArt;
  const moonLoss = nelmArt - nelmAll;
  const hazeLoss = aerosolLoss;
  const primary: SkyCause = capped
    ? "cloud"
    : hazeLoss >= LOSS_NOTICEABLE_MAG && hazeLoss > moonLoss && hazeLoss > lightLoss
      ? "haze"
      : moonLoss >= LOSS_NOTICEABLE_MAG && moonLoss > lightLoss
        ? "moon"
        : lightLoss >= LOSS_NOTICEABLE_MAG
          ? "light"
          : "none";
  return { primary, lightLoss, moonLoss, hazeLoss };
}

export function moonHours(dark: boolean[], moonAltitudes: number[]): [number, number] {
  let up = 0;
  let down = 0;
  dark.forEach((d, i) => {
    if (!d) return;
    if (moonAltitudes[i] > 0) up++;
    else down++;
  });
  return [up, down];
}
