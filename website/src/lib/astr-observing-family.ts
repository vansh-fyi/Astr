/**
 * Web port of the observing-family examples (docs/fixed-sky-qualification.md). The Dart code is the implementation;
 * both are held to docs/data/observing-family-vectors.json.
 *
 * Ported: a catalogue record's space motion, stellar aberration, the horizon projection, the refusal rules and the
 * words shown for them. Not ported, and taken from the app as inputs in the vectors: the Earth rotation matrix, the
 * observer's and the Sun's states from DE442s. This file makes no request of any kind.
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

export type ObservingCase = Shared & {
  operation: "fixedSky";
  utc: string;
  site: ObservingSite;
  record: FixedSkyRecord;
  chain: ObservingChain | null;
  computed: Direction | null;
};

export type ObservingVectors = { schema: number; scope: string; cases: ObservingCase[] };

const DEGREE = Math.PI / 180;
const SPEED_OF_LIGHT_KM_PER_SECOND = 299792.458;
const KM_PER_AU = 149597870.7;
const SECONDS_PER_JULIAN_YEAR = 365.25 * 86400;
const RADIANS_PER_MAS = Math.PI / (180 * 3600 * 1000);

/** The first and the first excluded instant of the qualified Earth-rotation dates. */
const ROTATION_START = Date.UTC(2000, 0, 1);
const ROTATION_END = Date.UTC(2027, 1, 27);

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

export type ObservingAnswer = { reading: ObservingReading; computed: Direction | null };

/** What this port computes for one case. It reads the inputs and never the expected reading. */
export function observe(observingCase: ObservingCase): ObservingAnswer {
  const at = Date.parse(observingCase.utc);
  if (!(at >= ROTATION_START && at < ROTATION_END)) return { reading: sky(null, "Date not supported"), computed: null };
  const { record, site, chain } = observingCase;
  if (chain === null) throw new Error(`${observingCase.key}: a supported date needs the app's inputs`);
  // A star's unit direction; the kilometres per au only scale it away from zero for the aberration formula.
  const vector = fixedSkyVector(record, chain.tdbSeconds).map((v) => v * KM_PER_AU);
  if (!vector.every(Number.isFinite)) throw new Error(`${observingCase.key}: invalid record`);
  const direction = horizontal(vector, site, chain);
  return { reading: sky(direction, null), computed: direction };
}

/** Largest difference allowed between the two ports, degrees. */
export const PARITY_DEGREES = 1e-7;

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
  }
}
