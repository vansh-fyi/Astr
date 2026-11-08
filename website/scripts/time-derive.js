/*
 * Astr time rule: derivation and fit script.
 *
 * This script generates website/content/data/time-fit.json. Every number on
 * the Time page, every token in scale.css and every check in check-docs.mjs
 * traces back to this file. Nothing here is typed in by hand after the fact:
 * run it, read the report, commit the data.
 *
 * Usage:
 *   node website/scripts/time-derive.js           prints the report and writes the data file
 *   node website/scripts/time-derive.js --check   recomputes in memory and fails if the file differs
 *
 * The script is deterministic. It reads no clock, draws no random number, uses
 * fixed iteration counts and fixed starting points, and rounds every recorded
 * number to nine decimals so the same inputs give the same bytes.
 *
 * It has no import and no require, so it runs unchanged whatever module type
 * the package declares. Everything here is a PROPOSAL for the interface except
 * the measurements, which are labelled with what they are measured over (the
 * "span" strings).
 */

const fs = process.getBuiltinModule("fs");
const path = process.getBuiltinModule("path");

// ---------------------------------------------------------------------------
// Inputs
// ---------------------------------------------------------------------------

// Eccentricity of the orbit of the Earth. Taken from the owner's brief.
const ECCENTRICITY = 0.0167;

// How the two spring easing curves are delivered. "css" puts them in scale.css
// as linear() tokens; "inline" keeps them in tokens.ts and applies them as an
// inline style. The real-build test of the linear() tokens decides this.
const SPRING_DELIVERY = "css";

// The Fibonacci spacing steps. Their names are the spacing tokens f1 to f144.
const STEPS = [1, 2, 3, 5, 8, 13, 21, 34, 55, 89, 144];

// Steps from f13 upward are for the interface. Smaller ones are under 1.4
// frames at 60 Hz, which reads as a cut, so they are shown for the derivation only.
const FIRST_INTERFACE_STEP = 13;

// Golden ratio, and its powers used by the rule.
const PHI = (1 + Math.sqrt(5)) / 2;
const RATIO = Math.pow(PHI, 1.5);

// Constants from the International Astronomical Union (nominal values). They
// are not re-checked against a primary source here, so the data marks them unverified.
const GM_SUN = 1.32712440018e20; // m^3 per s^2
const ASTRONOMICAL_UNIT = 1.495978707e11; // m

// Orbital periods of the three inner Galilean moons of Jupiter, in days, as
// given in the owner's brief. Set PERIODS_CHECKED to true only after reading the
// source named in PERIODS_SOURCE, and then store the six-digit values there.
const PERIODS = { io: 1.769, europa: 3.551, ganymede: 7.155 };
const PERIODS_CHECKED = false;
const PERIODS_SOURCE =
  "The owner's brief. Not checked against a primary source (one read of the JPL planetary satellite mean elements page was attempted and is recorded in the SUMMARY).";

// One read of the JPL planetary satellite mean elements page, a public
// documentation page. Its P(days) column (the Laplace frame, JUP365 ephemeris)
// is recorded here as found. It agrees with the brief for Ganymede to three
// decimals and differs for Io and Europa, so the brief's periods stay unverified.
const JPL_READ = {
  url: "https://ssd.jpl.nasa.gov/sats/elem/",
  readOn: "2026-11-08",
  column: "P(days)",
  ephemeris: "JUP365",
  periodsDays: { io: 1.762732, europa: 3.525463, ganymede: 7.155588 },
};

// Fit settings.
const FIT_SAMPLES = 401; // least-squares samples, uniform in x
const MEASURE_POINTS = 2001; // error measurement points, uniform in x
const NM_ITERATIONS = 1500; // Nelder-Mead iterations, fixed
const DECIMALS = 3; // control points are rounded to three decimals
const MARGIN = 0.1; // threshold margin over the measured maximum
const MARGIN_WHY =
  "ten percent over the measured maximum, to absorb floating-point differences between machines; it is not a quality target";

// Spring settings.
const SPRING_STEP_TARGET = 34; // pixels of travel from spacing 55 to 89: one pixel is 1/34
const SPRING_MIN_POINTS = 16;
const SPRING_MAX_POINTS = 240;
const SPRING_TOLERANCE = 0.002; // interpolation tolerance of the linear() list
const SPRING_DECIMALS = 4;

// Sampling of the port check points.
const PORT_STEPS = 20; // 21 points, u = 0, 0.05, ..., 1
const PRECISION = 1e-9;

// Steps of the numerical integration of the literal path length curve.
const PATH_STEPS = 200000;

// ---------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------

function r9(x) {
  const v = Math.round(x * 1e9) / 1e9;
  return v === 0 ? 0 : v;
}

function roundTo(x, d) {
  const k = Math.pow(10, d);
  const v = Math.round(x * k) / k;
  return v === 0 ? 0 : v;
}

function clamp01(x) {
  return x < 0 ? 0 : x > 1 ? 1 : x;
}

// ---------------------------------------------------------------------------
// Kepler equation and the orbit profiles
// ---------------------------------------------------------------------------

// Solve M = E - e sin E for the eccentric anomaly E by Newton iteration.
function keplerE(M, e) {
  let E = M + e * Math.sin(M);
  for (let i = 0; i < 40; i++) {
    const d = (E - e * Math.sin(E) - M) / (1 - e * Math.cos(E));
    E -= d;
    if (Math.abs(d) < 1e-15) break;
  }
  return E;
}

// Progress along the line of apsides from perihelion towards aphelion, for a
// mean anomaly M = pi u. This is (1 - cos E) / 2, with E from the Kepler equation.
function half(u, e) {
  return (1 - Math.cos(keplerE(Math.PI * u, e))) / 2;
}

// The Kepler profiles. in: the first quarter of the half orbit, stretched to the
// unit range. out: the second quarter. in-out: the whole half orbit.
function orbitProfile(kind, u, e) {
  const h5 = half(0.5, e);
  if (kind === "in") return half(u / 2, e) / h5;
  if (kind === "out") return (half(0.5 + u / 2, e) - h5) / (1 - h5);
  return half(u, e);
}

// The same three shapes for a circular orbit (e = 0): pure sine curves.
function sineProfile(kind, u) {
  if (kind === "in") return 1 - Math.cos((Math.PI * u) / 2);
  if (kind === "out") return Math.sin((Math.PI * u) / 2);
  return (1 - Math.cos(Math.PI * u)) / 2;
}

// ---------------------------------------------------------------------------
// Cubic bezier
// ---------------------------------------------------------------------------

// y of a CSS cubic-bezier(x1, y1, x2, y2) at x, found by bisection on the curve parameter.
function bezierY(p, x) {
  const [x1, y1, x2, y2] = p;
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

// Nelder-Mead minimiser with a fixed iteration count. The parameters are clamped
// to the unit range inside the objective.
function nelderMead(f, start, iterations) {
  const n = start.length;
  const simplex = [start.slice()];
  for (let i = 0; i < n; i++) {
    const v = start.slice();
    v[i] = v[i] + (v[i] > 0.5 ? -0.1 : 0.1);
    simplex.push(v);
  }
  let values = simplex.map(f);
  for (let it = 0; it < iterations; it++) {
    const order = values.map((v, i) => i).sort((a, b) => values[a] - values[b]);
    const s = order.map((i) => simplex[i]);
    const fv = order.map((i) => values[i]);
    for (let i = 0; i <= n; i++) {
      simplex[i] = s[i];
      values[i] = fv[i];
    }
    const centroid = new Array(n).fill(0);
    for (let i = 0; i < n; i++) for (let j = 0; j < n; j++) centroid[j] += simplex[i][j] / n;
    const worst = simplex[n];
    const reflect = centroid.map((c, j) => c + (c - worst[j]));
    const fr = f(reflect);
    if (fr < values[0]) {
      const expand = centroid.map((c, j) => c + 2 * (c - worst[j]));
      const fe = f(expand);
      if (fe < fr) {
        simplex[n] = expand;
        values[n] = fe;
      } else {
        simplex[n] = reflect;
        values[n] = fr;
      }
    } else if (fr < values[n - 1]) {
      simplex[n] = reflect;
      values[n] = fr;
    } else {
      const contract = centroid.map((c, j) => c + 0.5 * (worst[j] - c));
      const fc = f(contract);
      if (fc < values[n]) {
        simplex[n] = contract;
        values[n] = fc;
      } else {
        for (let i = 1; i <= n; i++) {
          simplex[i] = simplex[i].map((x, j) => simplex[0][j] + 0.5 * (x - simplex[0][j]));
          values[i] = f(simplex[i]);
        }
      }
    }
  }
  let best = 0;
  for (let i = 1; i <= n; i++) if (values[i] < values[best]) best = i;
  return { x: simplex[best].map(clamp01), value: values[best] };
}

// Least-squares cubic-bezier fit to a profile. Endpoints are fixed at (0, 0) and
// (1, 1); the four free numbers are the inner control points, all within 0 and 1.
function fitBezier(profile, seeds) {
  const xs = [];
  const ys = [];
  for (let i = 0; i < FIT_SAMPLES; i++) {
    const x = i / (FIT_SAMPLES - 1);
    xs.push(x);
    ys.push(profile(x));
  }
  function rms(p) {
    const q = p.map(clamp01);
    let s = 0;
    for (let i = 0; i < xs.length; i++) {
      const d = bezierY(q, xs[i]) - ys[i];
      s += d * d;
    }
    return Math.sqrt(s / xs.length);
  }
  let best = null;
  for (const seed of seeds) {
    const r = nelderMead(rms, seed, NM_ITERATIONS);
    if (best === null || r.value < best.value) best = r;
  }
  return best.x;
}

// Error of a bezier against a profile on MEASURE_POINTS points uniform in x.
function measureError(p, profile) {
  let sum = 0;
  let max = 0;
  for (let i = 0; i < MEASURE_POINTS; i++) {
    const x = i / (MEASURE_POINTS - 1);
    const d = Math.abs(bezierY(p, x) - profile(x));
    sum += d * d;
    if (d > max) max = d;
  }
  return { rms: Math.sqrt(sum / MEASURE_POINTS), max };
}

// ---------------------------------------------------------------------------
// Damped harmonic oscillator
// ---------------------------------------------------------------------------

// Unit step response of x'' + 2 zeta w0 x' + w0^2 x = w0^2 for 0 < zeta < 1,
// with the natural period t0 = 2 pi / w0.
function oscillatorStep(t, t0, zeta) {
  if (t <= 0) return 0;
  const w0 = (2 * Math.PI) / t0;
  const root = Math.sqrt(1 - zeta * zeta);
  const wd = w0 * root;
  return 1 - Math.exp(-zeta * w0 * t) * (Math.cos(wd * t) + (zeta / root) * Math.sin(wd * t));
}

function formatLinear(values) {
  return "linear(" + values.map((v) => String(roundTo(v, SPRING_DECIMALS))).join(", ") + ")";
}

// ---------------------------------------------------------------------------
// The derivation
// ---------------------------------------------------------------------------

function derive() {
  const e = ECCENTRICITY;
  const out = {};
  out.version = 1;
  out.generatedBy = "website/scripts/time-derive.js";
  out.note =
    "Generated file. Do not edit by hand: run node website/scripts/time-derive.js. Every error figure carries its span.";
  out.eccentricity = e;
  out.springDelivery = SPRING_DELIVERY;
  out.precision = PRECISION;

  // (a) The ladder: T(f) = 1 ms times f^(3/2), rounded to the nearest whole millisecond.
  const ladderSteps = STEPS.map((f, i) => {
    const raw = Math.pow(f, 1.5);
    const ms = Math.round(raw);
    const prev = i > 0 ? Math.round(Math.pow(STEPS[i - 1], 1.5)) : null;
    const ratio = prev ? ms / prev : null;
    return {
      f,
      raw: r9(raw),
      ms,
      frames60: r9((ms * 60) / 1000),
      frames120: r9((ms * 120) / 1000),
      interface: f >= FIRST_INTERFACE_STEP,
      ratioToPrevious: ratio === null ? null : r9(ratio),
      ratioDeviationPercent: ratio === null ? null : r9(((ratio - RATIO) / RATIO) * 100),
    };
  });
  const interfaceRatios = ladderSteps.filter((s) => s.f > FIRST_INTERFACE_STEP && s.ratioDeviationPercent !== null);
  out.ladder = {
    rule: "T(f) = 1 ms times f^(3/2), rounded to the nearest whole millisecond (Kepler's third law: T is proportional to a^(3/2))",
    ratioPerStep: r9(RATIO),
    ratioNote: "phi^(3/2); consecutive Fibonacci numbers have ratio tending to phi, so consecutive durations have ratio tending to phi^(3/2)",
    rounding: "nearest whole millisecond; the finest display interval in use is 120 Hz (8.33 ms), so sub-millisecond differences are invisible, and integers mirror exactly into Dart Duration(milliseconds:)",
    firstInterfaceStep: FIRST_INTERFACE_STEP,
    steps: ladderSteps,
    maxRatioDeviationPercent: r9(Math.max(...interfaceRatios.map((s) => Math.abs(s.ratioDeviationPercent)))),
    maxRatioDeviationSpan:
      "percent difference between the ratio of consecutive rounded durations and phi^(3/2), for the interface steps f21 to f144 against their predecessors",
    top: { f: 144, ms: 1728, cubeOf: 12, note: "144^(3/2) = 12^3 = 1728" },
    provenance: "computed here; the rule is the owner's decision D-01",
  };

  // (b) The Earth facts.
  const a = ASTRONOMICAL_UNIT;
  const vPeri = Math.sqrt(GM_SUN * (2 / (a * (1 - e)) - 1 / a));
  const vAph = Math.sqrt(GM_SUN * (2 / (a * (1 + e)) - 1 / a));
  const speedRatio = (1 + e) / (1 - e);
  // Literal path length against mean anomaly. Arc length from perihelion in
  // units of the semi-major axis: ds/dE = sqrt(1 - e^2 cos^2 E).
  function literalDeviation(spanE, spanM) {
    const h = spanE / PATH_STEPS;
    let s = 0;
    const cum = new Array(PATH_STEPS + 1);
    cum[0] = 0;
    let prev = Math.sqrt(1 - e * e);
    for (let i = 1; i <= PATH_STEPS; i++) {
      const E = i * h;
      const g = Math.sqrt(1 - e * e * Math.cos(E) * Math.cos(E));
      s += ((prev + g) / 2) * h;
      cum[i] = s;
      prev = g;
    }
    let max = 0;
    for (let i = 0; i <= PATH_STEPS; i++) {
      const E = i * h;
      const M = E - e * Math.sin(E);
      const d = Math.abs(cum[i] / s - M / spanM);
      if (d > max) max = d;
    }
    return max;
  }
  const literalHalf = literalDeviation(Math.PI, Math.PI);
  const literalFull = literalDeviation(2 * Math.PI, 2 * Math.PI);
  out.earth = {
    checked: false,
    constants: {
      gmSun: GM_SUN,
      gmSunUnit: "m^3 per s^2",
      astronomicalUnit: ASTRONOMICAL_UNIT,
      astronomicalUnitUnit: "m",
      source: "IAU nominal values; not re-checked against a primary source (unverified)",
    },
    visViva: "v^2 = GM (2/r - 1/a), with r = a(1 - e) at perihelion and r = a(1 + e) at aphelion",
    perihelionSpeedKmPerS: r9(vPeri / 1000),
    aphelionSpeedKmPerS: r9(vAph / 1000),
    speedRatio: r9(speedRatio),
    speedRatioFormula: "(1 + e) / (1 - e)",
    speedRatioSqrt: r9(Math.sqrt(speedRatio)),
    speedRatioSqrtPercent: r9((Math.sqrt(speedRatio) - 1) * 100),
    speedRatioSqrtNote: "the speed varies by this percent either side of the circular speed",
    briefSpeedRatio: 1.0346,
    briefSpeedRatioNote:
      "the owner's working figure; it does not follow from e = 0.0167 (the computed value is used and the discrepancy is reported)",
    literalPathLength: {
      description: "path length of the ellipse from perihelion against mean anomaly, compared with a straight line",
      halfOrbit: {
        maxDeviation: r9(literalHalf),
        span: "fraction of the half-orbit path length, over mean anomaly 0 to pi, " + (PATH_STEPS + 1) + " points; normalised by the half-orbit path length",
      },
      fullOrbit: {
        maxDeviation: r9(literalFull),
        span: "fraction of the full-orbit path length, over mean anomaly 0 to 2 pi, " + (PATH_STEPS + 1) + " points; normalised by the full-orbit path length",
      },
    },
    provenance: "computed here from the Kepler equation and the vis-viva equation",
  };

  // (c) The Kepler profiles against their sine references.
  const kinds = ["in", "out", "inOut"];
  const kindName = (k) => (k === "inOut" ? "in-out" : k);
  const keplerFn = (k) => (u) => orbitProfile(kindName(k), u, e);
  const sineFn = (k) => (u) => sineProfile(kindName(k), u);
  const skew = {};
  for (const k of kinds) {
    let max = 0;
    let at = 0;
    for (let i = 0; i < MEASURE_POINTS; i++) {
      const u = i / (MEASURE_POINTS - 1);
      const d = Math.abs(keplerFn(k)(u) - sineFn(k)(u));
      if (d > max) {
        max = d;
        at = u;
      }
    }
    skew[k] = {
      maxAbsSkew: r9(max),
      at: r9(at),
      span: "fraction of the 0 to 1 range, over u in [0, 1], " + MEASURE_POINTS + " points",
    };
  }
  out.kepler = {
    equation: "M = E - e sin E",
    progress: "half(u) = (1 - cos E) / 2 for mean anomaly M = pi u, from perihelion (u = 0) to aphelion (u = 1)",
    halfAtQuarter: r9(half(0.5, e)),
    halfAtQuarterNote: "half(1/2): the progress along the axis after a quarter of the period; a circle gives exactly 1/2",
    skew,
    provenance: "computed here by Newton iteration on the Kepler equation",
  };

  // (d) The fits.
  const seedSets = {
    in: [[0.361, 0, 0.674, 0.487], [0.4, 0, 0.7, 0.5], [0.3, 0.05, 0.6, 0.4]],
    out: [[0.326, 0.513, 0.639, 1], [0.3, 0.5, 0.6, 1], [0.4, 0.6, 0.7, 0.95]],
    inOut: [[0.37, 0, 0.63, 1], [0.4, 0, 0.6, 1], [0.3, 0.1, 0.7, 0.9]],
  };
  const fits = {};
  let largestShift = 0;
  for (const k of kinds) {
    const result = {};
    for (const which of ["kepler", "sine"]) {
      const profile = which === "kepler" ? keplerFn(k) : sineFn(k);
      const free = fitBezier(profile, seedSets[k]);
      const rounded = free.map((v) => roundTo(v, DECIMALS));
      const eu = measureError(free, profile);
      const er = measureError(rounded, profile);
      const spanText = "fraction of the 0 to 1 range, over x in [0, 1], " + MEASURE_POINTS + " points";
      result[which] = {
        unrounded: free.map(r9),
        points: rounded,
        unroundedError: { rms: r9(eu.rms), max: r9(eu.max), span: spanText },
        roundedError: { rms: r9(er.rms), max: r9(er.max), span: spanText },
        threshold: r9(er.max * (1 + MARGIN)),
        thresholdRule: "maximum rounded error times (1 + margin)",
      };
    }
    let shift = 0;
    for (let j = 0; j < 4; j++) shift = Math.max(shift, Math.abs(result.kepler.points[j] - result.sine.points[j]));
    result.controlPointShift = r9(shift);
    result.controlPointShiftNote = "largest difference of any of the four control numbers between the Kepler fit and the sine fit";
    largestShift = Math.max(largestShift, shift);
    fits[k] = result;
  }
  out.fit = {
    method:
      "least squares by Nelder-Mead on " + FIT_SAMPLES + " samples uniform in x, " + NM_ITERATIONS +
      " iterations, three fixed starting points each with the best kept; endpoints fixed at (0, 0) and (1, 1); all four free numbers within 0 and 1 (y within 0 and 1 is a design choice: the spring owns overshoot); control numbers rounded to " +
      DECIMALS + " decimals",
    margin: MARGIN,
    marginWhy: MARGIN_WHY,
    largestControlPointShift: r9(largestShift),
    tokens: { "ease-orbit-in": "in", "ease-orbit-out": "out", "ease-orbit-in-out": "inOut" },
    kinds: fits,
    provenance: "computed here; the Kepler fits become the tokens, the sine fits are the comparison",
  };

  // (e) The spring: damped harmonic oscillator, natural period T0 = f55 ms.
  const t0 = Math.round(Math.pow(55, 1.5));
  const horizon = Math.round(Math.pow(89, 1.5));
  const zetas = { bouncy: roundTo(Math.pow(PHI, -2), 9), soft: roundTo(Math.pow(PHI, -1), 9) };
  const spring = {};
  for (const name of ["bouncy", "soft"]) {
    const z = zetas[name];
    const root = Math.sqrt(1 - z * z);
    const wd = ((2 * Math.PI) / t0) * root;
    const overshoot = Math.exp((-Math.PI * z) / root);
    const peakTime = Math.PI / wd;
    // Last time the error exceeds one pixel of the 34 pixel travel.
    let lastTime = 0;
    for (let ms = 0; ms <= 4 * horizon; ms += 0.1) {
      if (Math.abs(oscillatorStep(ms, t0, z) - 1) > 1 / SPRING_STEP_TARGET) lastTime = ms;
    }
    // The linear() list: samples uniform over the horizon, fewest points that interpolate within tolerance.
    let count = SPRING_MIN_POINTS;
    let interpError = 0;
    for (; count <= SPRING_MAX_POINTS; count++) {
      interpError = 0;
      for (let seg = 0; seg < count - 1; seg++) {
        const ua = seg / (count - 1);
        const ub = (seg + 1) / (count - 1);
        const ya = oscillatorStep(ua * horizon, t0, z);
        const yb = oscillatorStep(ub * horizon, t0, z);
        for (let k = 0; k <= 20; k++) {
          const u = ua + ((ub - ua) * k) / 20;
          const lin = ya + (yb - ya) * ((u - ua) / (ub - ua));
          interpError = Math.max(interpError, Math.abs(lin - oscillatorStep(u * horizon, t0, z)));
        }
      }
      if (interpError <= SPRING_TOLERANCE) break;
    }
    if (count > SPRING_MAX_POINTS) throw new Error("no linear() list within tolerance up to " + SPRING_MAX_POINTS + " points");
    const values = [];
    for (let i = 0; i < count; i++) values.push(roundTo(oscillatorStep((i / (count - 1)) * horizon, t0, z), SPRING_DECIMALS));
    const beforeSnap = values[count - 1];
    values[count - 1] = 1;
    // Total error of the final list, snapped end included, on a fine grid.
    let finalError = 0;
    for (let seg = 0; seg < count - 1; seg++) {
      const ua = seg / (count - 1);
      const ub = (seg + 1) / (count - 1);
      for (let k = 0; k <= 20; k++) {
        const u = ua + ((ub - ua) * k) / 20;
        const lin = values[seg] + (values[seg + 1] - values[seg]) * ((u - ua) / (ub - ua));
        finalError = Math.max(finalError, Math.abs(lin - oscillatorStep(u * horizon, t0, z)));
      }
    }
    spring[name] = {
      zeta: z,
      zetaFormula: name === "bouncy" ? "phi^-2" : "phi^-1",
      overshoot: r9(overshoot),
      overshootFormula: "exp(-pi zeta / sqrt(1 - zeta^2))",
      peakTimeMs: r9(peakTime),
      firstUndershoot: r9(overshoot * overshoot),
      firstUndershootNote: "the second extremum, below the target; amplitude is the overshoot squared",
      secondOvershoot: r9(Math.pow(overshoot, 3)),
      lastTimeErrorAboveOnePixelMs: r9(lastTime),
      onePixelError: r9(1 / SPRING_STEP_TARGET),
      valueAtHorizon: r9(oscillatorStep(horizon, t0, z)),
      linear: {
        points: count,
        decimals: SPRING_DECIMALS,
        tolerance: SPRING_TOLERANCE,
        interpolationError: r9(interpError),
        interpolationErrorSpan:
          "fraction of the 0 to 1 range, linear interpolation of the unsnapped samples against the true response, 21 points per segment, over the horizon of " + horizon + " ms",
        valueBeforeSnap: beforeSnap,
        snappedEndError: r9(1 - oscillatorStep(horizon, t0, z)),
        snappedEndErrorSpan: "fraction of the 0 to 1 range, at the end of the horizon of " + horizon + " ms",
        finalListError: r9(finalError),
        finalListErrorSpan:
          "fraction of the 0 to 1 range, the finished list (snapped end included) against the true response, 21 points per segment, over the horizon of " + horizon + " ms",
        value: formatLinear(values),
        values,
      },
    };
  }
  out.spring = {
    equation: "x'' + 2 zeta w0 x' + w0^2 x = w0^2 (unit step), w0 = 2 pi / T0",
    t0Ms: t0,
    t0Step: "f55",
    horizonMs: horizon,
    horizonStep: "f89",
    validOnlyAtDurationMs: horizon,
    validityNote:
      "the list is sampled over the horizon and stretched to the unit interval, so the token is valid only when used with a duration of " +
      horizon + " ms (f89); at any other duration the effective natural period changes",
    oneUnitError: "1/" + SPRING_STEP_TARGET + ": one pixel of the 34 pixel travel from spacing 55 to 89",
    bouncy: spring.bouncy,
    soft: spring.soft,
    provenance: "computed here; the damping ratios and the use are a proposal",
  };

  // (f) Resonance of Io, Europa and Ganymede.
  const P = [PERIODS.io, PERIODS.europa, PERIODS.ganymede];
  const n = P.map((p) => 360 / p);
  const residual = n[0] - 3 * n[1] + 2 * n[2];
  const tolerance = P.reduce((acc, p, i) => acc + (360 * 0.0005 * [1, 3, 2][i]) / (p * p), 0);
  const neighbourFactor = ((RATIO - 1) * (RATIO - 2)) / (RATIO * RATIO);
  function ambient(stepName, baseMs) {
    return {
      base: stepName,
      basePeriodMs: baseMs,
      periodsMs: [baseMs, 2 * baseMs, 4 * baseMs],
      writtenAs: [
        "var(--time-" + stepName + ")",
        "calc(var(--time-" + stepName + ") * 2)",
        "calc(var(--time-" + stepName + ") * 4)",
      ],
      onlyBaseOnLadder: true,
      startPhasesRad: ["pi", "0", "0"],
    };
  }
  out.resonance = {
    periodsDays: PERIODS,
    periodsChecked: PERIODS_CHECKED,
    periodsSource: PERIODS_SOURCE,
    jplRead: {
      url: JPL_READ.url,
      readOn: JPL_READ.readOn,
      column: JPL_READ.column,
      ephemeris: JPL_READ.ephemeris,
      periodsDays: JPL_READ.periodsDays,
      residualDegPerDay: r9(
        360 / JPL_READ.periodsDays.io - (3 * 360) / JPL_READ.periodsDays.europa + (2 * 360) / JPL_READ.periodsDays.ganymede,
      ),
      agreesWithBrief: {
        io: Math.abs(JPL_READ.periodsDays.io - PERIODS.io) < 0.0005,
        europa: Math.abs(JPL_READ.periodsDays.europa - PERIODS.europa) < 0.0005,
        ganymede: Math.abs(JPL_READ.periodsDays.ganymede - PERIODS.ganymede) < 0.0015,
      },
      note:
        "the P column of the JPL mean elements table; for Io and Europa it differs from the periods in the brief, the reason was not investigated here, so the brief's periods are not confirmed and the relation is shown as computed from the brief's figures only",
    },
    ratios: { europaOverIo: r9(P[1] / P[0]), ganymedeOverEuropa: r9(P[2] / P[1]) },
    meanMotionsDegPerDay: n.map(r9),
    laplaceRelation: "n1 - 3 n2 + 2 n3 = 0",
    residualDegPerDay: r9(residual),
    roundingToleranceDegPerDay: r9(tolerance),
    roundingToleranceNote:
      "worst case: the periods are quoted to three decimals (half a thousandth of a day each), and the residual weights the three mean motions by 1, 3 and 2",
    verdict: Math.abs(residual) <= tolerance ? "zero within the rounding of the quoted periods" : "not zero within rounding",
    exactSetResidual: r9(1 - 3 / 2 + 2 / 4),
    exactSetNote: "periods P, 2P, 4P give n(1 - 3/2 + 2/4) = 0 exactly",
    resonanceAngle: {
      relation: "phi1 - 3 phi2 + 2 phi3 stays constant; with start phases (pi, 0, 0) it stays pi (180 degrees)",
      constantDeg: 180,
      tripleConjunctionValueDeg: 0,
      note: "all three at the same angle would give 0, so a triple conjunction cannot happen",
    },
    ladderNeighbour: {
      ratio: r9(RATIO),
      factor: r9(neighbourFactor),
      factorFormula: "(r - 1)(r - 2) / r^2 with r = phi^(3/2)",
      angleDriftDegPerBasePeriod: r9(360 * neighbourFactor),
      note: "periods P, rP, r^2P taken from consecutive ladder steps leave n1 - 3 n2 + 2 n3 = factor times n1, not zero: the guarantee does not hold",
    },
    sets: [ambient("f144", ladderSteps[10].ms), ambient("f89", ladderSteps[9].ms)],
    provenance: "computed here; the loop rule is a proposal",
  };

  // (g) Port sample points.
  const points = [];
  for (let i = 0; i <= PORT_STEPS; i++) points.push(r9(i / PORT_STEPS));
  const tokenPoints = {
    in: fits.in.kepler.points,
    out: fits.out.kepler.points,
    inOut: fits.inOut.kepler.points,
  };
  const samples = {};
  for (const k of kinds) {
    samples[k] = {
      kepler: points.map((u) => r9(keplerFn(k)(u))),
      sine: points.map((u) => r9(sineFn(k)(u))),
      token: points.map((u) => r9(bezierY(tokenPoints[k], u))),
    };
  }
  out.port = {
    precision: PRECISION,
    precisionNote: "values are rounded to nine decimals; the port must agree within this",
    points,
    samples,
    oscillator: {
      timesMs: points.map((u) => r9(u * horizon)),
      bouncy: points.map((u) => r9(oscillatorStep(u * horizon, t0, zetas.bouncy))),
      soft: points.map((u) => r9(oscillatorStep(u * horizon, t0, zetas.soft))),
    },
    scalars: {
      literalHalfOrbit: r9(literalHalf),
      literalFullOrbit: r9(literalFull),
      laplaceResidual: r9(residual),
      ladderNeighbourFactor: r9(neighbourFactor),
      keplerHalfAtQuarter: r9(half(0.5, e)),
    },
    literalPathSteps: PATH_STEPS,
  };
  return out;
}

// ---------------------------------------------------------------------------
// Report and file
// ---------------------------------------------------------------------------

function report(d) {
  const lines = [];
  lines.push("Astr time rule: derivation report (e = " + d.eccentricity + ", spring delivery " + d.springDelivery + ")");
  lines.push("");
  lines.push("Ladder, T(f) = 1 ms times f^1.5, nearest millisecond (ratio per step phi^1.5 = " + d.ladder.ratioPerStep + ")");
  for (const s of d.ladder.steps) {
    lines.push(
      "  f" + s.f + "  raw " + s.raw + "  ms " + s.ms + "  frames60 " + s.frames60 + "  " + (s.interface ? "interface" : "derivation only") +
        (s.ratioToPrevious ? "  ratio " + s.ratioToPrevious + " (" + s.ratioDeviationPercent + " %)" : ""),
    );
  }
  lines.push("  largest ratio deviation, interface steps: " + d.ladder.maxRatioDeviationPercent + " %");
  lines.push("");
  lines.push("Earth");
  lines.push("  perihelion " + d.earth.perihelionSpeedKmPerS + " km/s, aphelion " + d.earth.aphelionSpeedKmPerS + " km/s (constants unverified)");
  lines.push("  speed ratio (1+e)/(1-e) = " + d.earth.speedRatio + " (the brief says " + d.earth.briefSpeedRatio + "); square root " + d.earth.speedRatioSqrt);
  lines.push("  literal path length, max deviation from linear: " + d.earth.literalPathLength.halfOrbit.maxDeviation + " over the half orbit, " + d.earth.literalPathLength.fullOrbit.maxDeviation + " over the full orbit");
  lines.push("");
  lines.push("Kepler profiles, skew against the sine references (fraction of the 0 to 1 range)");
  for (const k of ["in", "out", "inOut"]) lines.push("  " + k + ": " + d.kepler.skew[k].maxAbsSkew + " at u = " + d.kepler.skew[k].at);
  lines.push("  half(1/2) = " + d.kepler.halfAtQuarter);
  lines.push("");
  lines.push("Bezier fits (control numbers; maximum error of the rounded curve; threshold)");
  for (const k of ["in", "out", "inOut"]) {
    const f = d.fit.kinds[k];
    lines.push("  " + k + " kepler " + f.kepler.points.join(", ") + "  max " + f.kepler.roundedError.max + "  rms " + f.kepler.roundedError.rms + "  threshold " + f.kepler.threshold);
    lines.push("  " + k + " sine   " + f.sine.points.join(", ") + "  max " + f.sine.roundedError.max + "  rms " + f.sine.roundedError.rms + "  shift " + f.controlPointShift);
  }
  lines.push("");
  lines.push("Spring, T0 = " + d.spring.t0Ms + " ms, horizon " + d.spring.horizonMs + " ms");
  for (const name of ["bouncy", "soft"]) {
    const s = d.spring[name];
    lines.push(
      "  " + name + " zeta " + s.zeta + "  overshoot " + s.overshoot + "  undershoot " + s.firstUndershoot + "  second overshoot " + s.secondOvershoot +
        "  within 1/34 from " + s.lastTimeErrorAboveOnePixelMs + " ms  at horizon " + s.valueAtHorizon,
    );
    lines.push("    linear(): " + s.linear.points + " points, interpolation error " + s.linear.interpolationError + ", snapped end error " + s.linear.snappedEndError + ", final list error " + s.linear.finalListError);
  }
  lines.push("");
  lines.push("Resonance");
  lines.push("  residual " + d.resonance.residualDegPerDay + " deg/day, rounding tolerance " + d.resonance.roundingToleranceDegPerDay + " -> " + d.resonance.verdict);
  lines.push("  ladder neighbours: factor " + d.resonance.ladderNeighbour.factor + ", drift " + d.resonance.ladderNeighbour.angleDriftDegPerBasePeriod + " deg per base period");
  for (const s of d.resonance.sets) lines.push("  set " + s.base + ": " + s.periodsMs.join(", ") + " ms");
  return lines.join("\n");
}

function main() {
  const dataPath = path.resolve(path.dirname(process.argv[1]), "..", "content", "data", "time-fit.json");
  const text = JSON.stringify(derive(), null, 2) + "\n";
  if (process.argv.includes("--check")) {
    let current = null;
    try {
      current = fs.readFileSync(dataPath, "utf8");
    } catch {
      current = null;
    }
    if (current !== text) {
      console.error("time-fit.json differs from what this script computes. Run: node website/scripts/time-derive.js");
      process.exit(1);
    }
    console.log("ok   time-fit.json equals what the derivation script computes");
    return;
  }
  console.log(report(JSON.parse(text)));
  fs.writeFileSync(dataPath, text);
  console.log("\nwrote " + dataPath);
}

main();
