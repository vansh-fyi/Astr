/*
 * Port of the time maths in scripts/time-derive.js, used by the Time page demos and checked against
 * content/data/time-fit.json by scripts/time-port-probe.mjs (run from check-docs.mjs).
 *
 * Dependency free, erasable TypeScript syntax only (types and interfaces, no enums, no imports), so Node can load
 * it directly with type stripping. Every constant arrives as an argument: nothing is imported or typed in here.
 * The durations and curves are a PROPOSAL; the functions are plain mathematics.
 */

/** The Fibonacci spacing steps; the names of the time tokens f1 to f144. */
export const FIBONACCI_STEPS: readonly number[] = [1, 2, 3, 5, 8, 13, 21, 34, 55, 89, 144];

/** Kepler's third law as a proportion rule: a motion spanning step f takes f^(3/2) milliseconds, before rounding. */
export function durationRaw(f: number): number {
  return Math.pow(f, 1.5);
}

/** The duration token of step f in milliseconds: f^(3/2) rounded to the nearest whole millisecond. */
export function durationMs(f: number): number {
  return Math.round(durationRaw(f));
}

/** Frames a duration lasts at a refresh rate in hertz. */
export function framesAt(ms: number, hz: number): number {
  return (ms * hz) / 1000;
}

/** Solve the Kepler equation M = E - e sin E for the eccentric anomaly E by Newton iteration. */
export function keplerE(M: number, e: number): number {
  let E = M + e * Math.sin(M);
  for (let i = 0; i < 40; i++) {
    const d = (E - e * Math.sin(E) - M) / (1 - e * Math.cos(E));
    E -= d;
    if (Math.abs(d) < 1e-15) break;
  }
  return E;
}

/** Progress along the line of apsides, (1 - cos E) / 2, for the mean anomaly M = pi u. */
export function half(u: number, e: number): number {
  return (1 - Math.cos(keplerE(Math.PI * u, e))) / 2;
}

/** The three shapes of the curves: a quarter orbit in, a quarter orbit out, a half orbit in and out. */
export type OrbitKind = "in" | "out" | "in-out";

/** The Kepler profile of a curve at u in 0 to 1, for eccentricity e. */
export function orbitProfile(kind: OrbitKind, u: number, e: number): number {
  const h5 = half(0.5, e);
  if (kind === "in") return half(u / 2, e) / h5;
  if (kind === "out") return (half(0.5 + u / 2, e) - h5) / (1 - h5);
  return half(u, e);
}

/** The same shapes for a circular orbit: pure sine curves. */
export function sineProfile(kind: OrbitKind, u: number): number {
  if (kind === "in") return 1 - Math.cos((Math.PI * u) / 2);
  if (kind === "out") return Math.sin((Math.PI * u) / 2);
  return (1 - Math.cos(Math.PI * u)) / 2;
}

/** Control numbers of a CSS cubic-bezier(x1, y1, x2, y2); the end points are fixed at (0, 0) and (1, 1). */
export type BezierPoints = readonly [number, number, number, number];

/** y of a cubic-bezier at x, found by bisection on the curve parameter. */
export function bezierY(points: BezierPoints, x: number): number {
  const [x1, y1, x2, y2] = points;
  if (x <= 0) return 0;
  if (x >= 1) return 1;
  let lo = 0;
  let hi = 1;
  for (let i = 0; i < 60; i++) {
    const t = (lo + hi) / 2;
    const mt = 1 - t;
    const bx = 3 * mt * mt * t * x1 + 3 * mt * t * t * x2 + t * t * t;
    if (bx < x) lo = t;
    else hi = t;
  }
  const t = (lo + hi) / 2;
  const mt = 1 - t;
  return 3 * mt * mt * t * y1 + 3 * mt * t * t * y2 + t * t * t;
}

/** Root mean square and maximum absolute error of a bezier against a profile, on n points uniform in x over 0 to 1. */
export function bezierError(points: BezierPoints, profile: (u: number) => number, n: number): { rms: number; max: number } {
  let sum = 0;
  let max = 0;
  for (let i = 0; i < n; i++) {
    const x = i / (n - 1);
    const d = Math.abs(bezierY(points, x) - profile(x));
    sum += d * d;
    if (d > max) max = d;
  }
  return { rms: Math.sqrt(sum / n), max };
}

/** Unit step response of x'' + 2 zeta w0 x' + w0^2 x = w0^2 for 0 < zeta < 1, with natural period t0 = 2 pi / w0. */
export function oscillatorStep(t: number, t0: number, zeta: number): number {
  if (t <= 0) return 0;
  const w0 = (2 * Math.PI) / t0;
  const root = Math.sqrt(1 - zeta * zeta);
  const wd = w0 * root;
  return 1 - Math.exp(-zeta * w0 * t) * (Math.cos(wd * t) + (zeta / root) * Math.sin(wd * t));
}

/** First overshoot of the step response: exp(-pi zeta / sqrt(1 - zeta^2)). */
export function overshoot(zeta: number): number {
  return Math.exp((-Math.PI * zeta) / Math.sqrt(1 - zeta * zeta));
}

/**
 * Greatest distance of the literal path length curve from a straight line: the arc length of the ellipse from
 * perihelion against the mean anomaly, over the half orbit (0 to pi, normalised by the half-orbit path length)
 * or the full orbit (0 to 2 pi, normalised by the full-orbit path length).
 */
export function literalCurveDeviation(e: number, span: "half" | "full", steps: number): number {
  const spanE = span === "half" ? Math.PI : 2 * Math.PI;
  const h = spanE / steps;
  const cum: number[] = new Array(steps + 1);
  cum[0] = 0;
  let s = 0;
  let prev = Math.sqrt(1 - e * e);
  for (let i = 1; i <= steps; i++) {
    const E = i * h;
    const g = Math.sqrt(1 - e * e * Math.cos(E) * Math.cos(E));
    s += ((prev + g) / 2) * h;
    cum[i] = s;
    prev = g;
  }
  let max = 0;
  for (let i = 0; i <= steps; i++) {
    const E = i * h;
    const M = E - e * Math.sin(E);
    const d = Math.abs(cum[i] / s - M / spanE);
    if (d > max) max = d;
  }
  return max;
}

/** The ratio of the speeds at perihelion and aphelion, (1 + e) / (1 - e). */
export function speedRatio(e: number): number {
  return (1 + e) / (1 - e);
}

/** Relative size of n1 - 3 n2 + 2 n3 for periods P, rP, r^2 P: (r - 1)(r - 2) / r^2 times n1. */
export function ladderNeighbourFactor(r: number): number {
  return ((r - 1) * (r - 2)) / (r * r);
}

/** n1 - 3 n2 + 2 n3 in degrees per day for three orbital periods in days. */
export function laplaceResidual(periods: readonly [number, number, number]): number {
  const [p1, p2, p3] = periods;
  return 360 / p1 - (3 * 360) / p2 + (2 * 360) / p3;
}

/**
 * Resonance angle phi1 - 3 phi2 + 2 phi3 in degrees at time t, for loop periods p1, p2, p3 and start phases in
 * degrees. It is constant when 1/p1 - 3/p2 + 2/p3 = 0.
 */
export function resonanceAngle(
  t: number,
  periods: readonly [number, number, number],
  phases: readonly [number, number, number],
): number {
  const phi = (i: number): number => phases[i] + (360 * t) / periods[i];
  return phi(0) - 3 * phi(1) + 2 * phi(2);
}
