/**
 * Web port of the Objects visibility scorer (Phase 18, plan 18-11, CAT-08). The Dart code in
 * lib/features/catalog/domain/services/catalogue_visibility.dart is the implementation and
 * scripts/astr_object_visibility.py is the reference; all three are held to docs/data/object-visibility-vectors.json.
 *
 * Ported: the classification of an object's altitude samples against the night's hourly sky into strong and usable
 * intervals (with and without forecast cloud), the strict five-tier ladder, the chosen window, the reasons an object is
 * not scored and the local from/until label. Not ported: the altitude samples themselves (the vectors carry them), the
 * sky model that gives each hour its limiting magnitude, and the observer's time zone (an offset table is taken from the
 * vectors). This file makes no request of any kind.
 *
 * Times are integer milliseconds since the epoch. A transition between two samples is rounded as floor(x + 0.5).
 */

export const HOUR = 3_600_000;
export const MINUTE = 60_000;
export const DAY = 86_400_000;

export type VisibilityFamily = "star" | "planet" | "moon" | "asteroid" | "comet" | "deepSky" | "satellite" | "sun";
export type MagnitudeKind = "visualApparent" | "absolute" | "cometTotal" | "integratedExtended" | "otherBand" | "unknown";
export type VisibilityCause =
  | "unsupportedPosition" | "staleOrbit" | "calculationFailed" | "unknownBrightness" | "incompatibleBrightness"
  | "unsupportedFamily" | "unavailableZone" | "skyUnavailable" | "noAstronomicalNight";
export type VisibilityStatus = "rated" | "notVisible" | "tooCloudy" | "ended" | "unavailable";
export type VisibilityTier = "excellent" | "good" | "fair" | "poor" | "veryPoor";

/** `[startMs, endMs, twilight]` where twilight is 1 for the bright-planet nautical-twilight estimate. */
export type Span = [number, number, number];

export type SkyHour = { dark: boolean; sun: number; nelm: number; cloud: number | null };

export type VisibilityCase = {
  key: string;
  group: string;
  label: string;
  note: string;
  night: { startUtc: string; endUtc: string };
  family: VisibilityFamily;
  magnitude: { value: number | null; kind: MagnitudeKind; estimated: boolean };
  geometry: { startUtc: string; stepSeconds: number; samples: [number, number][] } | null;
  geometryCause?: VisibilityCause;
  sky: { startUtc: string; hours: SkyHour[] } | null;
  skyCause?: VisibilityCause;
  clock?: { initialMinutes: number; changes: { atUtc: string; minutes: number }[] };
  intervals: Intervals;
  references: { at: string; expected: VisibilityResult; want: Record<string, unknown> }[];
};

export type Layer = { strong: Span[]; usable: Span[] };
export type Intervals = { cause: VisibilityCause } | { cloudMissing: boolean; clear: Layer; forecast: Layer };

export type VisibilityWindow = { startMs: number; endMs: number; strength: "strong" | "usable"; ongoing: boolean; twilight: boolean };
export type Clock = { kind: "from" | "until"; hour: number; minute: number; dayOffset: number };

export type VisibilityResult = {
  status: VisibilityStatus;
  cause: VisibilityCause | null;
  tier: VisibilityTier | null;
  strongMs: number;
  usableMs: number;
  strongWindows: Span[];
  usableWindows: Span[];
  window: VisibilityWindow | null;
  cloudIncluded: boolean | null;
  twilightEstimate: boolean;
  endedAtMs: number | null;
  clock?: Clock | null;
};

export type VisibilityVectors = {
  schema: number;
  scope: string;
  policy: {
    usable: { altitudeAboveDegrees: number; magnitudeMarginAtLeast: number; cloudAtMost: number };
    strong: { altitudeAboveDegrees: number; magnitudeMarginAtLeast: number; cloudAtMost: number };
    twilightPlanet: { sunAtMostDegrees: number; magnitudeAtMost: number; altitudeAtLeastDegrees: number; cloudAtMost: number };
    tiers: { excellentStrongOverMinutes: number; goodStrongOverMinutes: number; fairUsableOverMinutes: number; poorUsableOverMinutes: number };
  };
  cases: VisibilityCase[];
};

/** The limits, the same numbers as the Dart code. The cloud limits are the sky model's cloudUsableMax and cloudStarryMax. */
export const POLICY: VisibilityVectors["policy"] = {
  usable: { altitudeAboveDegrees: 10, magnitudeMarginAtLeast: 0, cloudAtMost: 0.7 },
  strong: { altitudeAboveDegrees: 30, magnitudeMarginAtLeast: 1, cloudAtMost: 0.5 },
  twilightPlanet: { sunAtMostDegrees: -12, magnitudeAtMost: 0, altitudeAtLeastDegrees: 10, cloudAtMost: 0.7 },
  tiers: { excellentStrongOverMinutes: 60, goodStrongOverMinutes: 30, fairUsableOverMinutes: 60, poorUsableOverMinutes: 30 },
};

const toMs = (text: string): number => Date.parse(text);
const finite = (x: unknown): x is number => typeof x === "number" && Number.isFinite(x);

/** The part of [a, b] where a linearly changing altitude is above (strict) or at least (not strict) `level`. */
function above(a: number, b: number, altA: number, altB: number, level: number, strict: boolean): [number, number] | null {
  const okA = strict ? altA > level : altA >= level;
  const okB = strict ? altB > level : altB >= level;
  if (okA && okB) return [a, b];
  if (!okA && !okB) return null;
  const f = (level - altA) / (altB - altA);
  const t = Math.min(Math.max(Math.floor(a + f * (b - a) + 0.5), a), b);
  return okA ? [a, t] : [t, b];
}

function add(spans: Span[], piece: [number, number] | null, twilight: boolean): void {
  if (piece === null || piece[1] <= piece[0]) return;
  const last = spans[spans.length - 1];
  if (last && last[1] === piece[0]) {
    last[1] = piece[1];
    last[2] = last[2] || twilight ? 1 : 0;
  } else {
    spans.push([piece[0], piece[1], twilight ? 1 : 0]);
  }
}

/** The classified intervals of the case, or the cause when the evidence is not enough to score the object. */
export function classify(c: VisibilityCase): Intervals {
  const nightStart = toMs(c.night.startUtc);
  const nightEnd = toMs(c.night.endUtc);
  const family = c.family;
  const value = c.magnitude.value;
  if (family === "sun" || family === "satellite") return { cause: "unsupportedFamily" };
  if (c.geometry === null) return { cause: c.geometryCause ?? "calculationFailed" };
  const start = toMs(c.geometry.startUtc);
  const step = c.geometry.stepSeconds * 1000;
  const samples = c.geometry.samples.map(([offset, altitude]) => [start + Math.trunc(offset) * 1000, altitude] as [number, number]);
  if (nightEnd <= nightStart) return { cause: "noAstronomicalNight" };
  let valid = step > 0 && samples.length >= 2 && samples.every(([, altitude]) => finite(altitude));
  for (let i = 1; valid && i < samples.length; i++) {
    const d = samples[i][0] - samples[i - 1][0];
    if (d <= 0 || d > step) valid = false;
  }
  valid = valid && samples[0][0] <= nightStart && samples[samples.length - 1][0] >= nightEnd;
  if (!valid) return { cause: "calculationFailed" };
  if (!finite(value)) return { cause: "unknownBrightness" };
  if (c.magnitude.kind !== "visualApparent" || family === "deepSky" || family === "comet") return { cause: "incompatibleBrightness" };
  if (c.sky === null) return { cause: c.skyCause ?? "skyUnavailable" };
  const skyStart = toMs(c.sky.startUtc);
  const hours = c.sky.hours;
  for (const h of hours) {
    if (!finite(h.sun) || !finite(h.nelm) || (h.cloud !== null && !(finite(h.cloud) && h.cloud >= 0 && h.cloud <= 1))) {
      return { cause: "skyUnavailable" };
    }
  }
  if (hours.length === 0 || skyStart > nightStart || skyStart + hours.length * HOUR < nightEnd) return { cause: "skyUnavailable" };

  const tw = POLICY.twilightPlanet;
  const planetTwilight = family === "planet" && value <= tw.magnitudeAtMost;
  const overlapping = hours.filter((_, i) => skyStart + i * HOUR < nightEnd && skyStart + (i + 1) * HOUR > nightStart);
  if (!overlapping.some((h) => h.dark) && !(planetTwilight && overlapping.some((h) => h.sun <= tw.sunAtMostDegrees))) {
    return { cause: "noAstronomicalNight" };
  }

  const markSet = new Set<number>([nightStart, nightEnd]);
  for (const [t] of samples) if (t > nightStart && t < nightEnd) markSet.add(t);
  for (let i = 0; i <= hours.length; i++) {
    const t = skyStart + i * HOUR;
    if (t > nightStart && t < nightEnd) markSet.add(t);
  }
  const marks = [...markSet].sort((x, y) => x - y);

  const layers = { clear: { strong: [], usable: [] }, forecast: { strong: [], usable: [] } } as { clear: Layer; forecast: Layer };
  let cloudMissing = false;
  let span = 0;
  for (let m = 0; m + 1 < marks.length; m++) {
    const a = marks[m];
    const b = marks[m + 1];
    while (samples[span + 1][0] < b) span++;
    const [t0, a0] = samples[span];
    const [t1, a1] = samples[span + 1];
    const altA = a0 + (a1 - a0) * ((a - t0) / (t1 - t0));
    const altB = a0 + (a1 - a0) * ((b - t0) / (t1 - t0));
    const hour = hours[Math.floor((a - skyStart) / HOUR)];
    const cloud = hour.cloud;
    let usablePiece: [number, number] | null = null;
    let strongPiece: [number, number] | null = null;
    let twilight = false;
    if (hour.dark) {
      const margin = hour.nelm - value;
      if (margin >= POLICY.usable.magnitudeMarginAtLeast) usablePiece = above(a, b, altA, altB, POLICY.usable.altitudeAboveDegrees, true);
      if (margin >= POLICY.strong.magnitudeMarginAtLeast) strongPiece = above(a, b, altA, altB, POLICY.strong.altitudeAboveDegrees, true);
    } else if (planetTwilight && hour.sun <= tw.sunAtMostDegrees) {
      usablePiece = above(a, b, altA, altB, tw.altitudeAtLeastDegrees, false);
      twilight = true;
    }
    add(layers.clear.usable, usablePiece, twilight);
    add(layers.clear.strong, strongPiece, false);
    if (usablePiece !== null && cloud === null) cloudMissing = true;
    if (cloud !== null) {
      if (cloud <= POLICY.usable.cloudAtMost) add(layers.forecast.usable, usablePiece, twilight);
      if (cloud <= POLICY.strong.cloudAtMost) add(layers.forecast.strong, strongPiece, false);
    }
  }
  return { cloudMissing, clear: layers.clear, forecast: layers.forecast };
}

function clip(spans: Span[], lo: number, hi: number): Span[] {
  const out: Span[] = [];
  for (const [s, e, t] of spans) {
    const s2 = Math.max(s, lo);
    const e2 = Math.min(e, hi);
    if (e2 > s2) out.push([s2, e2, t]);
  }
  return out;
}

const total = (spans: Span[]): number => spans.reduce((sum, [s, e]) => sum + (e - s), 0);

export function tierOf(strong: number, usable: number): VisibilityTier | null {
  const t = POLICY.tiers;
  if (strong > t.excellentStrongOverMinutes * MINUTE) return "excellent";
  if (strong > t.goodStrongOverMinutes * MINUTE) return "good";
  if (usable > t.fairUsableOverMinutes * MINUTE) return "fair";
  if (usable > t.poorUsableOverMinutes * MINUTE) return "poor";
  if (usable > 0) return "veryPoor";
  return null;
}

function emptyResult(status: VisibilityStatus, cause: VisibilityCause | null = null): VisibilityResult {
  return {
    status, cause, tier: null, strongMs: 0, usableMs: 0, strongWindows: [], usableWindows: [], window: null,
    cloudIncluded: null, twilightEstimate: false, endedAtMs: null,
  };
}

/** The result at a reference instant: the evaluated interval is what is left of the night from the reference. */
export function project(c: VisibilityCase, classified: Intervals, reference: number): VisibilityResult {
  if ("cause" in classified) return emptyResult("unavailable", classified.cause);
  const nightStart = toMs(c.night.startUtc);
  const nightEnd = toMs(c.night.endUtc);
  const missing = classified.cloudMissing;
  const layer = missing ? classified.clear : classified.forecast;
  const lo = Math.max(reference, nightStart);
  const left = lo < nightEnd;
  const strongR = left ? clip(layer.strong, lo, nightEnd) : [];
  const usableR = left ? clip(layer.usable, lo, nightEnd) : [];
  const clearR = left ? clip(classified.clear.usable, lo, nightEnd) : [];
  const past = reference > nightStart ? clip(layer.usable, nightStart, Math.min(reference, nightEnd)) : [];
  if (usableR.length > 0) {
    const out = emptyResult("rated");
    const pool = strongR.length > 0 ? strongR : usableR;
    const ongoing = pool.filter((w) => w[0] <= reference);
    const chosen = ongoing.length > 0 ? ongoing[0] : [...pool].sort((x, y) => y[1] - y[0] - (x[1] - x[0]) || x[0] - y[0])[0];
    out.tier = tierOf(total(strongR), total(usableR));
    out.strongMs = total(strongR);
    out.usableMs = total(usableR);
    out.strongWindows = strongR;
    out.usableWindows = usableR;
    out.window = { startMs: chosen[0], endMs: chosen[1], strength: strongR.length > 0 ? "strong" : "usable", ongoing: ongoing.length > 0, twilight: chosen[2] === 1 };
    out.cloudIncluded = !missing;
    out.twilightEstimate = usableR.some((w) => w[2] === 1);
    return out;
  }
  if (!missing && clearR.length > 0) {
    const out = emptyResult("tooCloudy");
    out.cloudIncluded = true;
    return out;
  }
  if (past.length > 0) {
    const out = emptyResult("ended");
    out.cloudIncluded = !missing;
    out.endedAtMs = past[past.length - 1][1];
    return out;
  }
  return emptyResult("notVisible");
}

const floorDiv = (a: number, b: number): number => Math.floor(a / b);

function localParts(instant: number, offsets: NonNullable<VisibilityCase["clock"]>): [number, number, number] {
  let minutes = offsets.initialMinutes;
  for (const change of offsets.changes) if (toMs(change.atUtc) <= instant) minutes = change.minutes;
  const local = instant + minutes * MINUTE;
  return [floorDiv(local, HOUR) % 24, floorDiv(local, MINUTE) % 60, floorDiv(local, DAY)];
}

/** The window's local label: "until" while it is under way, otherwise "from". From rounds up, until rounds down. */
export function clock(result: VisibilityResult, reference: number, offsets: NonNullable<VisibilityCase["clock"]>): Clock | null {
  const w = result.window;
  if (w === null) return null;
  const until = w.ongoing;
  const instant = until ? floorDiv(w.endMs, MINUTE) * MINUTE : -floorDiv(-w.startMs, MINUTE) * MINUTE;
  const [hour, minute, day] = localParts(instant, offsets);
  return { kind: until ? "until" : "from", hour, minute, dayOffset: day - localParts(reference, offsets)[2] };
}

/** What the vectors hold for one case, recomputed here. */
export function evaluate(c: VisibilityCase): { intervals: Intervals; references: { at: string; expected: VisibilityResult }[] } {
  const intervals = classify(c);
  const references = c.references.map((r) => {
    const reference = toMs(r.at);
    const expected = project(c, intervals, reference);
    if (c.clock) expected.clock = clock(expected, reference, c.clock);
    return { at: r.at, expected };
  });
  return { intervals, references };
}

function same(a: unknown, b: unknown): boolean {
  if (a === b) return true;
  if (typeof a !== typeof b || a === null || b === null || typeof a !== "object") return false;
  if (Array.isArray(a) !== Array.isArray(b)) return false;
  const ka = Object.keys(a as object);
  const kb = Object.keys(b as object);
  return ka.length === kb.length && ka.every((k) => same((a as Record<string, unknown>)[k], (b as Record<string, unknown>)[k]));
}

/** Throws on the first difference between this port and the shared vectors. */
export function assertVisibilityVectors(vectors: VisibilityVectors): void {
  if (!same(vectors.policy, POLICY)) throw new Error("the policy of the vectors differs from the policy of the port");
  for (const c of vectors.cases) {
    const got = evaluate(c);
    if (!same(got.intervals, c.intervals)) throw new Error(`${c.key}: classified intervals differ from the vectors`);
    c.references.forEach((r, i) => {
      if (!same(got.references[i].expected, r.expected)) {
        throw new Error(`${c.key} at ${r.at}: ${JSON.stringify(got.references[i].expected)} differs from ${JSON.stringify(r.expected)}`);
      }
    });
  }
}

/** Reads a result the way the app words it, for the worked examples on the science page. */
export function minutes(ms: number): number {
  return ms / MINUTE;
}
