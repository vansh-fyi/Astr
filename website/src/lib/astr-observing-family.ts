/**
 * Web port of the observing-family examples (docs/fixed-sky-qualification.md, docs/small-body-qualification.md). The
 * Dart code is the implementation; both are held to docs/data/observing-family-vectors.json.
 *
 * Ported: a catalogue record's space motion, two-body motion with its light time, JPL's two brightness laws, stellar
 * aberration, the horizon projection, the refusal rules these cases meet and the words shown for them.
 * Not ported, and taken from the app as inputs in the vectors: the Earth rotation matrix, the observer's and the Sun's
 * states and each planet's vector, all from DE442s. Not ported at all: the close-approach test for comets and asteroids,
 * and SGP4. This file makes no request of any kind.
 */

export type ObservingValue = { label: string; value: string | null };
export type ObservingReading = { values: ObservingValue[]; note: string | null };
export type ObservingSite = { name: string; latitudeDegrees: number; longitudeDegrees: number; heightMetres: number };

export type ObservingChain = {
  tdbSeconds: number;
  celestialToTerrestrial: number[][];
  observerKm: number[];
  observerVelocityKmPerSecond: number[];
  sunKm: number[];
  sunVelocityKmPerSecond: number[];
};

export type Direction = { altitudeDegrees: number; azimuthDegrees: number };

export type FixedSkyRecord = {
  raDegrees: number;
  decDegrees: number;
  epochJulianYear: number;
  pmRaCosDecMasPerYear: number | null;
  pmDecMasPerYear: number | null;
};

type Shared = {
  key: string;
  group: string;
  label: string;
  name: string;
  identifier: string;
  inputs: string;
  reading: ObservingReading;
};

export type SmallBodyOrbit = {
  source: string;
  schemaVersion: number;
  kind: "asteroid" | "comet";
  epochUtc: string;
  fetchedAtUtc: string;
  perihelionDistanceAu: number;
  eccentricity: number;
  inclinationDegrees: number;
  ascendingNodeDegrees: number;
  argumentOfPerihelionDegrees: number;
  perihelionTimeJdTdb: number;
  conditionCode: number | null;
  dataArcDays: number | null;
  absoluteMagnitude: number | null;
  slope: number | null;
};

/** What the provider lookup answered when it led to no orbit. */
export type LookupAnswer = { namespace: "sbdb" | "norad"; failure: "offline" | "decayed"; decayedOn: string | null };

export type ObservingComputed = Direction & { magnitude?: number | null };

export type ObservingCase = Shared & { utc?: string; computed: ObservingComputed | null } & (
    | { operation: "fixedSky"; utc: string; site: ObservingSite; record: FixedSkyRecord; chain: ObservingChain | null }
    | { operation: "body"; utc: string; site: ObservingSite; observerToBodyKm: number[]; chain: ObservingChain }
    | { operation: "smallBody"; utc: string; site: ObservingSite; orbit: SmallBodyOrbit; saved: boolean; chain: ObservingChain }
    | { operation: "naturalSatellite"; utc: string }
    | { operation: "passes"; utc: string; orbit: { fetchedAtUtc: string; meanMotionRevolutionsPerDay: number } }
    | { operation: "lookup"; lookup: LookupAnswer }
  );

export type ObservingVectors = { schema: number; scope: string; cases: ObservingCase[] };

const DEGREE = Math.PI / 180;
const SPEED_OF_LIGHT_KM_PER_SECOND = 299792.458;
const KM_PER_AU = 149597870.7;
const SECONDS_PER_JULIAN_YEAR = 365.25 * 86400;
const RADIANS_PER_MAS = Math.PI / (180 * 3600 * 1000);

/** The first and the first excluded instant of the qualified Earth-rotation dates. */
const ROTATION_START = Date.UTC(2000, 0, 1);
const ROTATION_END = Date.UTC(2027, 4, 20);

const norm = (v: number[]): number => Math.hypot(v[0], v[1], v[2]);

/** SPICE reception stellar aberration, as `stellarAberration` in the app. */
function aberrate(position: number[], velocity: number[]): number[] {
  const beta = velocity.map((v) => v / SPEED_OF_LIGHT_KM_PER_SECOND);
  const length = norm(position);
  const unit = position.map((v) => v / length);
  const radial = unit[0] * beta[0] + unit[1] * beta[1] + unit[2] * beta[2];
  const transverse = beta.map((v, i) => v - radial * unit[i]);
  const cosine = Math.sqrt(Math.max(0, 1 - (transverse[0] ** 2 + transverse[1] ** 2 + transverse[2] ** 2)));
  return position.map((v, i) => v * cosine + length * transverse[i]);
}

/** Geometric altitude and azimuth of a celestial vector from the site, after aberration. */
function horizontal(vector: number[], site: ObservingSite, chain: ObservingChain): Direction {
  const apparent = aberrate(vector, chain.observerVelocityKmPerSecond);
  const local = chain.celestialToTerrestrial.map((row) => row[0] * apparent[0] + row[1] * apparent[1] + row[2] * apparent[2]);
  const lat = site.latitudeDegrees * DEGREE;
  const lon = site.longitudeDegrees * DEGREE;
  const east = [-Math.sin(lon), Math.cos(lon), 0];
  const north = [-Math.sin(lat) * Math.cos(lon), -Math.sin(lat) * Math.sin(lon), Math.cos(lat)];
  const up = [Math.cos(lat) * Math.cos(lon), Math.cos(lat) * Math.sin(lon), Math.sin(lat)];
  const length = norm(local);
  const dot = (a: number[]) => (a[0] * local[0] + a[1] * local[1] + a[2] * local[2]) / length;
  const azimuth = Math.atan2(dot(east), dot(north)) / DEGREE;
  return {
    altitudeDegrees: Math.asin(Math.max(-1, Math.min(1, dot(up)))) / DEGREE,
    azimuthDegrees: azimuth < 0 ? azimuth + 360 : azimuth,
  };
}

/** A catalogue record's direction at this instant: straight-line space motion from its epoch. */
function fixedSkyVector(record: FixedSkyRecord, tdbSeconds: number): number[] {
  const ra = record.raDegrees * DEGREE;
  const dec = record.decDegrees * DEGREE;
  const toStar = [Math.cos(dec) * Math.cos(ra), Math.cos(dec) * Math.sin(ra), Math.sin(dec)];
  const east = [-Math.sin(ra), Math.cos(ra), 0];
  const north = [-Math.sin(dec) * Math.cos(ra), -Math.sin(dec) * Math.sin(ra), Math.cos(dec)];
  const eastRate = (record.pmRaCosDecMasPerYear ?? 0) * RADIANS_PER_MAS;
  const northRate = (record.pmDecMasPerYear ?? 0) * RADIANS_PER_MAS;
  const years = 2000 + tdbSeconds / SECONDS_PER_JULIAN_YEAR - record.epochJulianYear;
  return toStar.map((v, i) => v + years * (eastRate * east[i] + northRate * north[i]));
}

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const day = (at: Date): string => `${at.getUTCDate()} ${MONTHS[at.getUTCMonth()]} ${at.getUTCFullYear()}`;
const fetched = (utc: string, saved = false): string => `${saved ? "Saved orbit" : "Orbit"} fetched ${day(new Date(utc))}`;
const line = (...parts: (string | null)[]): string | null => parts.filter((p) => p !== null).join(" · ") || null;

const degrees = (value: number | undefined): string | null => (value === undefined ? null : `${value.toFixed(2)}°`);

function sky(direction: Direction | null, note: string | null): ObservingReading {
  return {
    values: [
      { label: "ALTITUDE", value: degrees(direction?.altitudeDegrees) },
      { label: "AZIMUTH", value: degrees(direction?.azimuthDegrees) },
    ],
    note,
  };
}

function withMagnitude(direction: Direction | null, magnitude: number | null, note: string | null): ObservingReading {
  const reading = sky(direction, note);
  reading.values.push({ label: "EST. MAGNITUDE", value: magnitude === null ? null : magnitude.toFixed(1) });
  return reading;
}

/** No satellite pass is computed here, so every cell is unavailable and the note says why. */
function noPass(note: string): ObservingReading {
  return { values: ["RISE", "PEAK", "SET"].map((label) => ({ label, value: null })), note };
}

// ------------------------------------------------------------------- comets and asteroids ----
const SUN_GM = 132712440041.27942;
const OBLIQUITY = (84381.448 / 3600) * DEGREE;
const WINDOW_DAYS = 365;

/** Stumpff functions C and S, by series near zero where the closed forms lose their digits. */
function stumpff(z: number): [number, number] {
  if (Math.abs(z) < 1) {
    let c = 0;
    let s = 0;
    let term = 1;
    for (let k = 0; k < 12; k++) {
      c += term / ((2 * k + 1) * (2 * k + 2));
      s += term / ((2 * k + 1) * (2 * k + 2) * (2 * k + 3));
      term *= -z / ((2 * k + 1) * (2 * k + 2));
    }
    return [c, s];
  }
  const y = Math.sqrt(Math.abs(z));
  if (z > 0) return [(1 - Math.cos(y)) / z, (y - Math.sin(y)) / (y * y * y)];
  return [(Math.cosh(y) - 1) / -z, (Math.sinh(y) - y) / (y * y * y)];
}

/** Heliocentric equatorial position, km, of a conic fixed by its perihelion, by universal variables. */
function conicAt(orbit: SmallBodyOrbit, tdbSeconds: number): number[] {
  const e = orbit.eccentricity;
  const q = orbit.perihelionDistanceAu * KM_PER_AU;
  const [i, node, peri] = [orbit.inclinationDegrees, orbit.ascendingNodeDegrees, orbit.argumentOfPerihelionDegrees].map((v) => v * DEGREE);
  const [cn, sn, cw, sw, ci, si] = [Math.cos(node), Math.sin(node), Math.cos(peri), Math.sin(peri), Math.cos(i), Math.sin(i)];
  const equatorial = ([x, y, z]: number[]) => [x, Math.cos(OBLIQUITY) * y - Math.sin(OBLIQUITY) * z, Math.sin(OBLIQUITY) * y + Math.cos(OBLIQUITY) * z];
  const speed = Math.sqrt((SUN_GM * (1 + e)) / q);
  const r0 = equatorial([cn * cw - sn * sw * ci, sn * cw + cn * sw * ci, sw * si]).map((v) => v * q);
  const v0 = equatorial([-cn * sw - sn * cw * ci, -sn * sw + cn * cw * ci, cw * si]).map((v) => v * speed);

  let dt = tdbSeconds - (orbit.perihelionTimeJdTdb - 2451545) * 86400;
  const alpha = (1 - e) / q;
  if (alpha > 0) {
    const period = (2 * Math.PI) / (Math.sqrt(SUN_GM) * alpha ** 1.5);
    dt -= period * Math.round(dt / period);
  }
  const target = Math.sqrt(SUN_GM) * dt;
  // e chi^3 S + q chi rises with chi, so the root is bracketed and bisected.
  let low = 0;
  let high = 1;
  const value = (chi: number) => e * chi ** 3 * stumpff(alpha * chi * chi)[1] + q * chi;
  while (value(high) < Math.abs(target)) high *= 2;
  for (let k = 0; k < 200; k++) {
    const middle = (low + high) / 2;
    if (value(middle) < Math.abs(target)) low = middle;
    else high = middle;
  }
  const chi = (Math.sign(target) * (low + high)) / 2;
  const [c, s] = stumpff(alpha * chi * chi);
  const f = 1 - (chi * chi * c) / q;
  const g = dt - (chi ** 3 * s) / Math.sqrt(SUN_GM);
  return r0.map((v, k) => f * v + g * v0[k]);
}

/** The refusal rules of `SmallBodyObserving` that need no ephemeris, in its order. Null lets the orbit through. */
function smallBodyRefusal(orbit: SmallBodyOrbit, at: number): string | null {
  const code = orbit.conditionCode;
  const elements = [orbit.perihelionDistanceAu, orbit.eccentricity, orbit.inclinationDegrees, orbit.ascendingNodeDegrees,
    orbit.argumentOfPerihelionDegrees, orbit.perihelionTimeJdTdb];
  if (orbit.source !== "jpl-sbdb" || orbit.schemaVersion !== 1 || (code !== null && (code < 0 || code > 9)) ||
      !elements.every(Number.isFinite) || orbit.perihelionDistanceAu <= 0 || orbit.eccentricity < 0)
    return "Orbit cannot be used";
  if (orbit.perihelionDistanceAu < 0.1) return "Orbit cannot be predicted here";
  if (!(code !== null ? code <= 5 : (orbit.dataArcDays ?? 0) >= 30)) return "Orbit not known well enough";
  if (Math.abs(at - Date.parse(orbit.epochUtc)) > WINDOW_DAYS * 86400000) return "Orbit too far from this date";
  return null;
}

/** JPL's H, G law for an asteroid; a comet without M1 and K1 stays unknown. */
function estimate(orbit: SmallBodyOrbit, sunAu: number, rangeAu: number, observerAu: number): number | null {
  if (orbit.kind !== "asteroid" || orbit.absoluteMagnitude === null || orbit.slope === null) return null;
  const phase = Math.acos(Math.max(-1, Math.min(1, (sunAu ** 2 + rangeAu ** 2 - observerAu ** 2) / (2 * sunAu * rangeAu))));
  if (phase / DEGREE > 120) return null;
  const half = Math.tan(phase / 2);
  const phi = (1 - orbit.slope) * Math.exp(-3.33 * half ** 0.63) + orbit.slope * Math.exp(-1.87 * half ** 1.22);
  return orbit.absoluteMagnitude + 5 * Math.log10(sunAu * rangeAu) - 2.5 * Math.log10(phi);
}

/** Position and brightness, with the light time iterated as the app does. */
function sightSmallBody(orbit: SmallBodyOrbit, site: ObservingSite, chain: ObservingChain): ObservingComputed {
  let delay = 0;
  let relative: number[] = [];
  for (let k = 0; k < 10; k++) {
    const fromSun = conicAt(orbit, chain.tdbSeconds - delay);
    // The Sun moves about 13 m/s, so a straight line over the light time is exact enough.
    relative = fromSun.map((v, i) => chain.sunKm[i] - chain.sunVelocityKmPerSecond[i] * delay + v - chain.observerKm[i]);
    const next = norm(relative) / SPEED_OF_LIGHT_KM_PER_SECOND;
    const done = Math.abs(next - delay) <= 1e-9;
    delay = next;
    if (done) break;
  }
  const sunAu = norm(conicAt(orbit, chain.tdbSeconds - delay)) / KM_PER_AU;
  const observerAu = norm(chain.sunKm.map((v, i) => v - chain.observerKm[i])) / KM_PER_AU;
  return { ...horizontal(relative, site, chain), magnitude: estimate(orbit, sunAu, norm(relative) / KM_PER_AU, observerAu) };
}

export type ObservingAnswer = { reading: ObservingReading; computed: ObservingComputed | null };

const supported = (utc: string): boolean => Date.parse(utc) >= ROTATION_START && Date.parse(utc) < ROTATION_END;

/** What this port computes for one case. It reads the inputs and never the expected reading. */
export function observe(observingCase: ObservingCase): ObservingAnswer {
  switch (observingCase.operation) {
    case "fixedSky": {
      const { record, site, chain, utc } = observingCase;
      if (!supported(utc)) return { reading: sky(null, "Date not supported"), computed: null };
      if (chain === null) throw new Error(`${observingCase.key}: a supported date needs the app's inputs`);
      // A star's unit direction; the kilometres per au only scale it away from zero for the aberration formula.
      const vector = fixedSkyVector(record, chain.tdbSeconds).map((v) => v * KM_PER_AU);
      if (!vector.every(Number.isFinite)) throw new Error(`${observingCase.key}: invalid record`);
      const direction = horizontal(vector, site, chain);
      return { reading: sky(direction, null), computed: direction };
    }
    case "body": {
      const { site, chain, observerToBodyKm, utc } = observingCase;
      if (!supported(utc)) return { reading: sky(null, "Date not supported"), computed: null };
      const direction = horizontal(observerToBodyKm, site, chain);
      return { reading: sky(direction, null), computed: direction };
    }
    case "smallBody": {
      const { orbit, site, chain, saved, utc } = observingCase;
      const stamp = fetched(orbit.fetchedAtUtc, saved);
      const refusal = smallBodyRefusal(orbit, Date.parse(utc)) ?? (supported(utc) ? null : "Date not supported");
      if (refusal !== null) return { reading: withMagnitude(null, null, line(refusal, stamp)), computed: null };
      const seen = sightSmallBody(orbit, site, chain);
      const magnitude = seen.magnitude ?? null;
      return { reading: withMagnitude(seen, magnitude, line(magnitude === null ? "Brightness unknown" : null, stamp)), computed: seen };
    }
    case "naturalSatellite":
      // Moons of other planets are listed by identity only (D-01): no kernel is bundled for any of them.
      return { reading: sky(null, "No position model for this body"), computed: null };
    case "passes":
      // No element-age limit is measured for any orbit class, so the app refuses every satellite (D-10).
      return { reading: noPass(line("Element age limit not measured", fetched(observingCase.orbit.fetchedAtUtc))!), computed: null };
    case "lookup": {
      const { namespace, failure, decayedOn } = observingCase.lookup;
      const note = failure === "offline" ? "Offline · no saved orbit" : decayedOn === null ? "Decayed" : `Decayed on ${day(new Date(decayedOn))}`;
      return { reading: namespace === "norad" ? noPass(note) : withMagnitude(null, null, note), computed: null };
    }
  }
}

/** Largest difference allowed between the two ports, degrees. */
export const PARITY_DEGREES = 1e-7;
export const PARITY_MAGNITUDE = 1e-6;

/**
 * Holds the port to the vectors the Dart tests write. Called while the example is rendered, so a disagreement fails the
 * build.
 */
export function assertObservingVectors(vectors: ObservingVectors): void {
  if (vectors.schema !== 1 || vectors.cases.length === 0) throw new Error("Observing vectors: unknown schema or empty");
  for (const observingCase of vectors.cases) {
    const answer = observe(observingCase);
    const where = `Observing vector ${observingCase.key}`;
    if (JSON.stringify(answer.reading) !== JSON.stringify(observingCase.reading))
      throw new Error(`${where}: shows ${JSON.stringify(answer.reading)}, the app shows ${JSON.stringify(observingCase.reading)}`);
    if ((answer.computed === null) !== (observingCase.computed === null)) throw new Error(`${where}: computed state differs`);
    if (answer.computed && observingCase.computed)
      for (const axis of ["altitudeDegrees", "azimuthDegrees"] as const)
        if (!(Math.abs(answer.computed[axis] - observingCase.computed[axis]) <= PARITY_DEGREES))
          throw new Error(`${where}: ${axis} is ${answer.computed[axis]}, the app has ${observingCase.computed[axis]}`);
    const [mine, theirs] = [answer.computed?.magnitude ?? null, observingCase.computed?.magnitude ?? null];
    if ((mine === null) !== (theirs === null) || (mine !== null && theirs !== null && !(Math.abs(mine - theirs) <= PARITY_MAGNITUDE)))
      throw new Error(`${where}: magnitude is ${mine}, the app has ${theirs}`);
  }
}
