/**
 * ISS viewing intervals (Phase 17, ISS-03): the web companion of
 * lib/features/catalog/data/services/iss_pass_visibility.dart. It classifies a geometric pass from the station's and
 * the Sun's values and replays the signals and orbit cases of test/fixtures/ephemeris/iss_visibility.json. It does not
 * port SGP4, the pass search or the planetary ephemeris, and it asks nobody for anything.
 */

export type IssPassReason = "veryLow" | "inEarthShadow" | "skyTooBright" | "noOverlap";

export type IssInterval = {
  startUtc: string | null; startAzimuth: number | null;
  peakUtc: string; peakAltitude: number; peakAzimuth: number;
  endUtc: string | null; endAzimuth: number | null;
};

export type IssVisibility = { class: "likely" | "notLikely" | "unknown"; reasons: IssPassReason[]; intervals: IssInterval[] };

export type IssReading = { values: { label: string; value: string | null }[]; note: string };

type Tent = { peak: number; at: number; slope: number };
type Site = { latitude: number; longitude: number; heightMetres: number };
type Orbit = { radiusKm: number; inclinationDegrees: number; nodeDegrees: number; argumentDegrees: number; degreesPerSecond: number };
type Sun = { distanceKm: number; declinationDegrees: number; longitudeDegrees: number; longitudeDegreesPerSecond: number };

export type IssPass = { riseUtc: string | null; peakUtc: string; setUtc: string | null; peakAltitudeDegrees: number };

export type IssCase = {
  key: string;
  label: string;
  kind: "signals" | "orbit";
  /** Whether the playground offers this case; the exact-boundary controls stay out of it. */
  show: boolean;
  window: { fromUtc: string; untilUtc: string };
  pass: IssPass;
  station?: { altitude: Tent[]; azimuthAtStartDegrees: number; azimuthPerSecond: number };
  sunlit?: Tent[] | null;
  sun?: Tent[] | Sun | null;
  observer?: Site;
  orbit?: Orbit;
  expected: IssVisibility;
  reading: IssReading;
};

export type IssVectors = {
  policy: {
    minimumPeakAltitudeDegrees: number; darkSunAltitudeDegrees: number; earthRadiusKm: number; sunRadiusKm: number;
    sweepSeconds: number; crossingPrecisionSeconds: number;
  };
  tolerance: { syntheticSeconds: number; altitudeDegrees: number; azimuthDegrees: number };
  cases: IssCase[];
};

/** The product rules and the shadow model, the same numbers as the Dart service. */
export const ISS_POLICY = {
  minimumPeakAltitudeDegrees: 10,
  darkSunAltitudeDegrees: -6,
  earthRadiusKm: 6378.137,
  sunRadiusKm: 695700,
  sweepSeconds: 30,
  crossingPrecisionSeconds: 0.001,
} as const;

export const ISS_PLACEHOLDER = "--:--";

type Vector = [number, number, number];
type Look = { altitude: number; azimuth: number };
type Signals = { sunlitMarginDegrees: (ms: number) => number; sunAltitudeDegrees: (ms: number) => number; station: (ms: number) => Look };

const RADIANS = Math.PI / 180;
const dot = (a: Vector, b: Vector) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];

/** How far, in degrees, any part of the Sun's disc stands clear of the Earth seen from the station. */
export function sunlitMarginDegrees(station: Vector, sun: Vector): number {
  const toSun: Vector = [sun[0] - station[0], sun[1] - station[1], sun[2] - station[2]];
  const cross: Vector = [
    toSun[2] * station[1] - toSun[1] * station[2],
    toSun[0] * station[2] - toSun[2] * station[0],
    toSun[1] * station[0] - toSun[0] * station[1],
  ];
  const apart = Math.atan2(Math.sqrt(dot(cross, cross)), -dot(toSun, station));
  const sunSize = Math.asin(ISS_POLICY.sunRadiusKm / Math.sqrt(dot(toSun, toSun)));
  const earthSize = Math.asin(ISS_POLICY.earthRadiusKm / Math.sqrt(dot(station, station)));
  return (apart + sunSize - earthSize) / RADIANS;
}

/** Bisection of the one change between left and right, in milliseconds. */
function change(holds: (at: number) => boolean, left: number, right: number, atLeft: boolean): number {
  let a = left;
  let b = right;
  while (b - a > ISS_POLICY.crossingPrecisionSeconds * 1000) {
    const middle = (a + b) / 2;
    if (holds(middle) === atLeft) a = middle;
    else b = middle;
  }
  return (a + b) / 2;
}

/** Golden-section search for where value is highest (sense 1) or lowest (-1) between left and right. */
function extremum(value: (at: number) => number, left: number, right: number, sense: number): number {
  const golden = 0.6180339887498949;
  let a = left;
  let b = right;
  while (b - a > ISS_POLICY.crossingPrecisionSeconds * 1000) {
    const c = b - golden * (b - a);
    const d = a + golden * (b - a);
    if (sense * value(c) > sense * value(d)) b = d;
    else a = c;
  }
  return (a + b) / 2;
}

/**
 * The parts of 0 to span, in milliseconds, where admits holds for value. The turning points are found first, so a part
 * shorter than the sweep step is not stepped over. Each value may turn at most once in two steps.
 */
function spans(value: (at: number) => number, admits: (v: number) => boolean, span: number): [number, number][] {
  const holds = (at: number) => {
    const v = value(at);
    if (!Number.isFinite(v)) throw new RangeError("not a number");
    return admits(v);
  };
  const sweep = ISS_POLICY.sweepSeconds * 1000;
  const samples: number[] = [];
  for (let at = 0; at < span; at += sweep) samples.push(at);
  samples.push(span);
  const values = samples.map(value);
  const turns = new Set(samples);
  for (let i = 1; i < samples.length - 1; i++) {
    const high = values[i] > values[i - 1] && values[i] >= values[i + 1];
    const low = values[i] < values[i - 1] && values[i] <= values[i + 1];
    if (high || low) turns.add(extremum(value, samples[i - 1], samples[i + 1], high ? 1 : -1));
  }
  // A turn inside the first or last step has no sample beyond it to show it.
  if (samples.length > 1) {
    for (const sense of [1, -1]) {
      turns.add(extremum(value, samples[0], samples[1], sense));
      turns.add(extremum(value, samples[samples.length - 2], samples[samples.length - 1], sense));
    }
  }
  const points = [...turns].sort((a, b) => a - b);
  const found: [number, number][] = [];
  let previous = points[0];
  let inside = holds(previous);
  let start = previous;
  for (const point of points.slice(1)) {
    if (holds(point) !== inside) {
      const at = change(holds, previous, point, inside);
      if (inside) found.push([start, at]);
      else start = at;
      inside = !inside;
    }
    previous = point;
  }
  if (inside) found.push([start, span]);
  return found;
}

const iso = (ms: number) => new Date(Math.round(ms)).toISOString();

/** The visibility of one geometric pass of a window. Null signals mean the Sun is unknown. */
export function classifyPass(pass: IssPass, window: { fromUtc: string; untilUtc: string }, signals: Signals | null): IssVisibility {
  const none = { intervals: [] as IssInterval[] };
  if (pass.peakAltitudeDegrees < ISS_POLICY.minimumPeakAltitudeDegrees) return { class: "notLikely", reasons: ["veryLow"], ...none };
  if (signals === null) return { class: "unknown", reasons: [], ...none };
  const start = Date.parse(pass.riseUtc ?? window.fromUtc);
  const span = Date.parse(pass.setUtc ?? window.untilUtc) - start;
  const peakAt = Date.parse(pass.peakUtc) - start;
  try {
    const lit = spans((at) => signals.sunlitMarginDegrees(start + at), (margin) => margin > 0, span);
    const dark = spans((at) => signals.sunAltitudeDegrees(start + at), (altitude) => altitude <= ISS_POLICY.darkSunAltitudeDegrees, span);
    const intervals: IssInterval[] = [];
    for (const [litFrom, litTo] of lit) {
      for (const [darkFrom, darkTo] of dark) {
        const begin = Math.max(litFrom, darkFrom);
        const finish = Math.min(litTo, darkTo);
        if (finish - begin <= ISS_POLICY.crossingPrecisionSeconds * 1000) continue;
        const startUnknown = begin === 0 && pass.riseUtc === null;
        const endUnknown = finish === span && pass.setUtc === null;
        let peak = begin;
        for (const candidate of [finish, ...(peakAt > begin && peakAt < finish ? [peakAt] : [])]) {
          if (signals.station(start + candidate).altitude > signals.station(start + peak).altitude) peak = candidate;
        }
        intervals.push({
          startUtc: startUnknown ? null : iso(start + begin),
          startAzimuth: startUnknown ? null : signals.station(start + begin).azimuth,
          peakUtc: iso(start + peak),
          peakAltitude: signals.station(start + peak).altitude,
          peakAzimuth: signals.station(start + peak).azimuth,
          endUtc: endUnknown ? null : iso(start + finish),
          endAzimuth: endUnknown ? null : signals.station(start + finish).azimuth,
        });
      }
    }
    if (intervals.length > 0) {
      intervals.sort((a, b) => Date.parse(a.peakUtc) - Date.parse(b.peakUtc));
      return { class: "likely", reasons: [], intervals };
    }
    const reasons: IssPassReason[] = [];
    if (lit.length === 0) reasons.push("inEarthShadow");
    if (dark.length === 0) reasons.push("skyTooBright");
    if (lit.length > 0 && dark.length > 0) reasons.push("noOverlap");
    return { class: "notLikely", reasons, ...none };
  } catch (error) {
    if (!(error instanceof RangeError)) throw error;
    return { class: "unknown", reasons: [], ...none };
  }
}

// ---- the made-up inputs of the shared cases -------------------------------

const tents = (parts: Tent[]) => (seconds: number) => Math.max(...parts.map((p) => p.peak - p.slope * Math.abs(seconds - p.at)));

function circular(o: Orbit, t: number): Vector {
  const u = (o.argumentDegrees + o.degreesPerSecond * t) * RADIANS;
  const node = o.nodeDegrees * RADIANS;
  const i = o.inclinationDegrees * RADIANS;
  return [
    o.radiusKm * (Math.cos(node) * Math.cos(u) - Math.sin(node) * Math.sin(u) * Math.cos(i)),
    o.radiusKm * (Math.sin(node) * Math.cos(u) + Math.cos(node) * Math.sin(u) * Math.cos(i)),
    o.radiusKm * Math.sin(u) * Math.sin(i),
  ];
}

function sunAt(s: Sun, t: number): Vector {
  const d = s.declinationDegrees * RADIANS;
  const l = (s.longitudeDegrees + s.longitudeDegreesPerSecond * t) * RADIANS;
  return [s.distanceKm * Math.cos(d) * Math.cos(l), s.distanceKm * Math.cos(d) * Math.sin(l), s.distanceKm * Math.sin(d)];
}

/** Altitude and azimuth of an Earth-fixed point from a WGS84 site. */
function lookFrom(site: Site, point: Vector): Look {
  const lat = site.latitude * RADIANS;
  const lon = site.longitude * RADIANS;
  const flattening = 1 / 298.257223563;
  const e2 = flattening * (2 - flattening);
  const n = 6378.137 / Math.sqrt(1 - e2 * Math.sin(lat) ** 2);
  const h = site.heightMetres / 1000;
  const x = point[0] - (n + h) * Math.cos(lat) * Math.cos(lon);
  const y = point[1] - (n + h) * Math.cos(lat) * Math.sin(lon);
  const z = point[2] - (n * (1 - e2) + h) * Math.sin(lat);
  const east = -Math.sin(lon) * x + Math.cos(lon) * y;
  const north = -Math.sin(lat) * Math.cos(lon) * x - Math.sin(lat) * Math.sin(lon) * y + Math.cos(lat) * z;
  const up = Math.cos(lat) * Math.cos(lon) * x + Math.cos(lat) * Math.sin(lon) * y + Math.sin(lat) * z;
  return {
    altitude: Math.asin(up / Math.sqrt(x * x + y * y + z * z)) / RADIANS,
    azimuth: (Math.atan2(east, north) / RADIANS + 360) % 360,
  };
}

function signalsOf(c: IssCase): Signals | null {
  const from = Date.parse(c.window.fromUtc);
  const seconds = (ms: number) => (ms - from) / 1000;
  if (c.kind === "signals") {
    if (!c.sunlit || !c.sun || !c.station) return null;
    const { altitude, azimuthAtStartDegrees, azimuthPerSecond } = c.station;
    const height = tents(altitude);
    const lit = tents(c.sunlit);
    const sun = tents(c.sun as Tent[]);
    return {
      sunlitMarginDegrees: (ms) => lit(seconds(ms)),
      sunAltitudeDegrees: (ms) => sun(seconds(ms)),
      station: (ms) => ({ altitude: height(seconds(ms)), azimuth: (azimuthAtStartDegrees + azimuthPerSecond * seconds(ms)) % 360 }),
    };
  }
  const site = c.observer!;
  const orbit = c.orbit!;
  const sun = c.sun as Sun;
  return {
    sunlitMarginDegrees: (ms) => sunlitMarginDegrees(circular(orbit, seconds(ms)), sunAt(sun, seconds(ms))),
    sunAltitudeDegrees: (ms) => lookFrom(site, sunAt(sun, seconds(ms))).altitude,
    station: (ms) => lookFrom(site, circular(orbit, seconds(ms))),
  };
}

// ---- the readout ------------------------------------------------------------

/** To the nearest second. Rounding happens here only, after the unrounded times were judged. */
const clock = (utc: string | null) => utc === null ? null : `${new Date(Date.parse(utc) + 500).toISOString().slice(11, 19)} UTC`;

/** Rounded down, so a pass under 10 degrees never reads 10.0. */
const degrees = (value: number) => `${(Math.floor(value * 10) / 10).toFixed(1)}\u00b0`;

const WORDS: Record<IssPassReason, string> = {
  veryLow: "Very low",
  inEarthShadow: "ISS in Earth\u2019s shadow",
  skyTooBright: "Sky too bright",
  noOverlap: "Sunlight and darkness do not overlap",
};

/** A likely pass shows its first viewing interval. Any other shows the geometric pass and why. */
export function readPass(pass: IssPass, visibility: IssVisibility): IssReading {
  const altitude = { label: "Maximum altitude", value: degrees(pass.peakAltitudeDegrees) };
  if (visibility.class === "likely") {
    const first = visibility.intervals[0];
    return {
      values: [
        { label: "Viewing starts", value: clock(first.startUtc) },
        { label: "Viewing peak", value: clock(first.peakUtc) },
        { label: "Viewing ends", value: clock(first.endUtc) },
        // The viewing interval may lie far below the pass maximum.
        { label: "Highest while viewing", value: degrees(first.peakAltitude) },
        altitude,
      ],
      note: [
        "Likely visible",
        first.startUtc === null ? "In progress at window start" : null,
        first.endUtc === null ? "Continues beyond predictions" : null,
        visibility.intervals.length > 1 ? `${visibility.intervals.length} viewing periods` : null,
        "Brightness unknown",
      ].filter((part) => part !== null).join(" \u00b7 "),
    };
  }
  return {
    values: [
      { label: "Pass starts", value: clock(pass.riseUtc) },
      { label: "Peak", value: clock(pass.peakUtc) },
      { label: "Pass ends", value: clock(pass.setUtc) },
      altitude,
    ],
    note: visibility.class === "unknown" ? "Visibility unknown" : visibility.reasons.map((r) => WORDS[r]).join(" \u00b7 "),
  };
}

/** One shared case classified here, with its readout. */
export function evaluateCase(c: IssCase): { visibility: IssVisibility; reading: IssReading } {
  const visibility = classifyPass(c.pass, c.window, signalsOf(c));
  return { visibility, reading: readPass(c.pass, visibility) };
}

/** Throws unless the port reproduces every case within the stated tolerances, readouts word for word. */
export function assertIssVectors(vectors: IssVectors): void {
  const differ = (key: string, what: string): never => {
    throw new Error(`${key}: ${what} differs from the reference`);
  };
  if (JSON.stringify(Object.entries(ISS_POLICY).sort()) !== JSON.stringify(Object.entries(vectors.policy).sort())) differ("policy", "a rule");
  for (const c of vectors.cases) {
    const { visibility, reading } = evaluateCase(c);
    const want = c.expected;
    if (visibility.class !== want.class || visibility.reasons.join() !== want.reasons.join()) differ(c.key, "the classification");
    if (visibility.intervals.length !== want.intervals.length) differ(c.key, "the number of intervals");
    want.intervals.forEach((expected, i) => {
      const got = visibility.intervals[i];
      for (const key of ["startUtc", "peakUtc", "endUtc"] as const) {
        const a = got[key];
        const b = expected[key];
        if ((a === null) !== (b === null) || (a !== null && b !== null && Math.abs(Date.parse(a) - Date.parse(b)) > vectors.tolerance.syntheticSeconds * 1000)) differ(c.key, key);
      }
      for (const [key, limit] of [["peakAltitude", vectors.tolerance.altitudeDegrees], ["startAzimuth", vectors.tolerance.azimuthDegrees], ["peakAzimuth", vectors.tolerance.azimuthDegrees], ["endAzimuth", vectors.tolerance.azimuthDegrees]] as const) {
        const a = got[key];
        const b = expected[key];
        if ((a === null) !== (b === null) || (a !== null && b !== null && Math.abs(((a - b + 540) % 360) - 180) > limit)) differ(c.key, key);
      }
    });
    if (JSON.stringify(reading) !== JSON.stringify(c.reading)) differ(c.key, "the readout");
  }
}
