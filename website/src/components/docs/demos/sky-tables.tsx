import katex from "katex";
import { readSource } from "@/lib/source";
import { assertAstrVectors } from "@/lib/sky-vectors";
import * as zone from "@/lib/astr-zone";
import * as sky from "@/lib/astr-sky";
import * as aurora from "@/lib/astr-aurora";
import { DocTable } from "@/components/docs/documentation";

const f = (x: number, d = 2): string => x.toFixed(d);

/** States whose cells are computed. Short names for the grid. */
const SHORT: Record<sky.SkyStateName, string> = {
  milkyWayVisible: "Milky Way",
  starrySkies: "Starry",
  planetsVisible: "Planets",
  fewStars: "Few stars",
  cloudy: "Cloudy",
  tooMuchLight: "Too much light",
};

/** One line saying how many cases the page's numbers were checked against. Fails the build on a mismatch. */
export function VectorStatus() {
  assertAstrVectors();
  const z = JSON.parse(readSource("test/fixtures/astr_zone_scale.vectors.json"));
  const s = JSON.parse(readSource("test/fixtures/astr_sky_model.vectors.json"));
  const count = (o: Record<string, unknown>): number =>
    Object.values(o).reduce<number>((n, v) => {
      if (Array.isArray(v)) return n + v.length;
      if (v && typeof v === "object" && Array.isArray((v as { cases?: unknown[] }).cases)) return n + (v as { cases: unknown[] }).cases.length;
      return n;
    }, 0);
  return (
    <p className="docs-vectorstatus">
      Every number below is computed by a TypeScript port that was checked at build time against {count(z) + count(s)}{" "}
      shared test cases, the same ones the Python and Dart implementations pass.
    </p>
  );
}

export function ZoneLadderTable() {
  assertAstrVectors();
  const rows = [0, ...zone.EDGES].map((lo, i) => ({ zone: i + 1, lo, hi: zone.EDGES[i] ?? null }));
  return (
    <div className="docs-table-wrap">
      <table className="docs-table">
        <caption>
          SQM and NELM are shown at the lower edge of each zone. Zone 9 has no upper edge.
        </caption>
        <thead>
          <tr>
            <th>Zone</th>
            <th>r from</th>
            <th>r to</th>
            <th>Artificial µcd/m²</th>
            <th>SQM</th>
            <th>NELM</th>
          </tr>
        </thead>
        <tbody>
          {rows.map((r) => (
            <tr key={r.zone}>
              <td>{r.zone}</td>
              <td>{r.lo}</td>
              <td>{r.hi ?? "none"}</td>
              <td>{f(zone.artificialUcdFromRatio(r.lo), 0)}</td>
              <td>{f(zone.sqmFromRatio(r.lo))}</td>
              <td>{f(zone.nelmFromSqm(zone.sqmFromRatio(r.lo)))}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

const SITES: [string, number][] = [
  ["Zone 1 (r = 0.1)", 0.1],
  ["Zone 3 (r = 0.9)", 0.9],
  ["Zone 5 (r = 3)", 3],
  ["Zone 7 (r = 12)", 12],
  ["Zone 8 (r = 30)", 30],
  ["Zone 9 (r = 60)", 60],
];
const MOONS: [string, [number, number] | null][] = [
  ["No moon", null],
  ["10% crescent, 40°", [0.1, 40]],
  ["Half, 40°", [0.5, 40]],
  ["Full, 20°", [1, 20]],
  ["Full, 40°", [1, 40]],
  ["Full, 70°", [1, 70]],
];

export function MoonGrid({ kV = 0.15, cloud = 0.1 }: { kV?: number; cloud?: number }) {
  assertAstrVectors();
  return (
    <div className="docs-table-wrap">
      <table className="docs-table">
        <caption>
          Cloud {cloud * 100}%, extinction k = {kV}. Each cell is the state, then the effective sky brightness in
          mag/arcsec² and the limiting magnitude. Moon positions are altitudes above the horizon.
        </caption>
        <thead>
          <tr>
            <th>Site</th>
            {MOONS.map(([name]) => (
              <th key={name}>{name}</th>
            ))}
          </tr>
        </thead>
        <tbody>
          {SITES.map(([name, r]) => (
            <tr key={name}>
              <td>{name}</td>
              {MOONS.map(([moon, m]) => {
                const b = m
                  ? sky.moonRatio({
                      obsZenithDeg: 0,
                      moonZenithDeg: 90 - m[1],
                      separationDeg: 90 - m[1],
                      phaseAngleDeg: sky.phaseAngleFromIllumination(m[0]),
                      kV,
                    })
                  : 0;
                // The hour from raw ratios: the state is chosen from its calibrated ratios, the sky brightness carries
                // the SQM offset once, and the limiting magnitude is the reported one (with the chart offset).
                const h = sky.hourQuality(true, cloud, r, b);
                return (
                  <td key={moon}>
                    {SHORT[sky.skyState(cloud, h.rArt, h.rEq)]} ({f(h.sqm, 1)}, {f(h.nelm, 1)})
                  </td>
                );
              })}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

const iacCheck = (): { aod550: number; elevation_m: number; measured_k: number } =>
  JSON.parse(readSource("test/fixtures/astr_sky_model.vectors.json")).iac_check;

/** The IAC whole-formula check as a sentence fragment, from the shared vectors and the TypeScript port. Clear sky only. */
export function IacCheck() {
  assertAstrVectors();
  const iac = iacCheck();
  return (
    <>
      an aerosol optical depth of {iac.aod550} at {iac.elevation_m} m gives {f(sky.extinctionKV(iac.aod550, iac.elevation_m), 3)}, against a
      measured median of {f(iac.measured_k, 3)} mag per airmass
    </>
  );
}

export function ExtinctionTable() {
  assertAstrVectors();
  const iac = iacCheck();
  const cases: [string, number, number][] = [
    ["Sea level, clean", 0.02, 0],
    ["Sea level, hazy", 0.1, 0],
    ["Sea level, polluted", 0.3, 0],
    ["1000 m, clean-air reference", 0.05, 1000],
    ["2400 m, clear (La Palma)", 0.03, 2400],
    ["4000 m, clear", 0.02, 4000],
  ];
  return (
    <div className="docs-table-wrap">
      <table className="docs-table">
        <caption>
          The measured median V-band extinction at the Roque de los Muchachos observatory (2400 m) on clear nights is{" "}
          {f(iac.measured_k, 3)} mag per airmass (IAC), against {f(sky.extinctionKV(iac.aod550, iac.elevation_m), 3)} from this
          formula at an optical depth of {iac.aod550}. That check holds for clear sky only.
        </caption>
        <thead>
          <tr>
            <th>Case</th>
            <th>AOD at 550 nm</th>
            <th>Elevation m</th>
            <th>P / P0</th>
            <th>k_V</th>
          </tr>
        </thead>
        <tbody>
          {cases.map(([name, aod, h]) => (
            <tr key={name}>
              <td>{name}</td>
              <td>{aod}</td>
              <td>{h}</td>
              <td>{f(sky.pressureRatio(h), 3)}</td>
              <td>{f(sky.extinctionKV(aod, h), 3)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

import { pythonNumber } from "@/lib/source";

const KERNEL_SOURCE = "scripts/apply_skyglow.py";

/** Parameters of the skyglow kernel, read from the pipeline source so the page cannot disagree with it. */
export function KernelParameters() {
  const names: [string, string, string, string][] = [
    ["F", "SCATTER_FRACTION", "Scatter fraction", "share of upward light that scatters horizontally (the script's default)"],
    ["L", "SCATTER_SCALE_KM", "Scale length, km", "exponential attenuation length"],
    ["d_0", "D_REF_KM", "Reference distance, km", "where the power law takes over"],
    ["\\beta", "SCATTER_POWER", "Power", "power-law falloff"],
    ["d_{\\max}", "MAX_RADIUS_KM", "Maximum radius, km", "scatter beyond this is dropped"],
    ["p", "PIXEL_KM", "Coarse pixel, km", "size of one pixel of the downsampled grid at the equator"],
    ["n", "DOWNSAMPLE", "Downsample factor", "15 arc-second pixels averaged into one coarse pixel"],
    ["h", "H3_RESOLUTION", "H3 resolution", "cell size of the stored zones"],
  ];
  return (
    <div className="docs-table-wrap">
      <table className="docs-table">
        <caption>Values are read from {KERNEL_SOURCE} when the site is built.</caption>
        <thead>
          <tr>
            <th>Symbol</th>
            <th>Meaning</th>
            <th>Value</th>
            <th>Script constant</th>
          </tr>
        </thead>
        <tbody>
          {names.map(([symbol, name, label, note]) => (
            <tr key={name}>
              <td dangerouslySetInnerHTML={{ __html: katex.renderToString(symbol, { throwOnError: true }) }} />
              <td>
                {label}: {note}.
              </td>
              <td>{pythonNumber(KERNEL_SOURCE, name)}</td>
              <td>
                <code>{name}</code>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

/** Contribution of one lit pixel at several distances, from the kernel formula and the script's constants. */
export function KernelTable({ fraction, radiance = 40 }: { fraction?: number; radiance?: number }) {
  const F = fraction ?? pythonNumber(KERNEL_SOURCE, "SCATTER_FRACTION");
  const L = pythonNumber(KERNEL_SOURCE, "SCATTER_SCALE_KM");
  const d0 = pythonNumber(KERNEL_SOURCE, "D_REF_KM");
  const beta = pythonNumber(KERNEL_SOURCE, "SCATTER_POWER");
  const max = pythonNumber(KERNEL_SOURCE, "MAX_RADIUS_KM");
  const k = (d: number): number => (d > max ? 0 : (F * Math.exp(-d / L)) / (1 + (d / d0) ** beta));
  return (
    <div className="docs-table-wrap">
      <table className="docs-table">
        <caption>
          F = {F}. One lit pixel of {radiance} nW/cm²/sr. A city is many such pixels, so its skyglow is far larger.
        </caption>
        <thead>
          <tr>
            <th>Distance km</th>
            <th>k(d)</th>
            <th>Contribution nW/cm²/sr</th>
          </tr>
        </thead>
        <tbody>
          {[5, 10, 20, 30, 50, 80].map((d) => (
            <tr key={d}>
              <td>{d}</td>
              <td>{k(d).toExponential(2)}</td>
              <td>{(radiance * k(d)).toPrecision(2)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

const signed = (x: number): string => `${x >= 0 ? "+" : ""}${f(x, 3)}`;
const pct = (x: number): string => `${f(x * 100, 1)}%`;
import accuracyData from "../../../../content/data/zone-accuracy.json";

/** The measured accuracy of the live zone release, read from content/data/zone-accuracy.json. Fails the build when the file does not add up. */
export function ZoneAccuracyTable({
  part,
  provenance = false,
}: {
  part: "accuracy" | "bands";
  /** Print the full provenance. Once per page is enough; the other table prints a short source line. */
  provenance?: boolean;
}) {
  const a = accuracyData;
  const bandTotal = a.bands.rows.reduce((n, b) => n + b.stations, 0);
  if (bandTotal !== a.bands.stations) throw new Error("zone-accuracy.json: band stations do not sum to the station count");
  const measured = a.bands.rows.filter((b) => b.status === "measured").reduce((n, b) => n + b.stations, 0);
  if (a.accuracy.n !== measured) throw new Error("zone-accuracy.json: the accuracy station count differs from the stations in measured bands");
  const short = (x: { path: string; sha256: string }): string => `${x.path.split("/").pop()} (SHA-256 ${x.sha256.slice(0, 8)}…)`;
  const source = provenance
    ? `Data: content/data/zone-accuracy.json. ${a.provenance}`
    : `Data: content/data/zone-accuracy.json, from ${short(a.sources.evaluation)} and ${short(a.sources.feasibility)}.`;
  const zones = (band: string): string => band.replace("-", " to ");

  if (part === "bands") {
    const t = a.bands.thresholds;
    return (
      <DocTable
        head={["Zones", "Stations", "Qualifying regions", "Status"]}
        rows={a.bands.rows.map((b) => [zones(b.band), String(b.stations), String(b.qualifyingRegions), b.status === "measured" ? "measured" : "**not validated**"])}
        caption={`${a.bands.stations} stations in ${a.bands.independentGroups} independent groups. A band is measured when it has at least ${t.stationsPerBand} stations in at least ${t.regionsPerBand} regions, each region with ${t.stationsPerRegionBand} or more. ${source}`}
      />
    );
  }
  const name: Record<string, string> = { bias: "Bias, mag/arcsec²", mae: "MAE, mag/arcsec²", rmse: "RMSE, mag/arcsec²", exact: "Exact zone", withinOne: "Within one zone" };
  return (
    <DocTable
      head={["Measure", "Value", "95% interval"]}
      rows={a.accuracy.rows.map((row) => {
        const share = row.measure === "exact" || row.measure === "withinOne";
        const show = (x: number): string => (share ? pct(x) : row.measure === "bias" ? signed(x) : f(x, 3));
        return [name[row.measure], show(row.value), `${show(row.interval95[0])} to ${show(row.interval95[1])}`];
      })}
      caption={`Release ${a.release}: ${a.accuracy.n} stations in ${a.accuracy.nGroups} groups, zones ${a.accuracy.zones}. Intervals are 95% bootstrap intervals over the groups. ${source}`}
    />
  );
}

import placesData from "../../../../content/data/zone-places-25.json";

/** The live release's zone at the 25 reference places, read from content/data/zone-places-25.json. Fails the build when the file does not add up. */
export function ZonePlacesTable({
  provenance = false,
}: {
  /** Print the full provenance instead of the short source line. */
  provenance?: boolean;
}) {
  const p = placesData;
  if (p.rows.length !== 25) throw new Error("zone-places-25.json must have 25 rows");
  for (const r of p.rows) {
    if ((r.zone === null) !== (r.coverage === "outside"))
      throw new Error(`zone-places-25.json: ${r.name} must have a zone exactly when it is inside the coverage`);
    if (r.nearestKeptStationKm <= p.matchRadiusKm)
      throw new Error(`zone-places-25.json: ${r.name} has a ground station within ${p.matchRadiusKm} km, so the caption no longer holds`);
  }
  const source = provenance
    ? `Data: content/data/zone-places-25.json. ${p.provenance}`
    : `Data: content/data/zone-places-25.json, from recheck-25.json (SHA-256 ${p.source.sha256.slice(0, 8)}…).`;
  // The caption sits outside the scrolling box, as DocTable places it, so the hashes never widen the table.
  return (
    <figure className="docs-table-figure">
      <div className="docs-table-wrap">
        <table className="docs-table">
          <thead>
            <tr>
              <th>Place</th>
              <th>Landmark</th>
              <th>Zone</th>
              <th>Nearest ground station, km</th>
            </tr>
          </thead>
          <tbody>
            {p.rows.map((r) => (
              <tr key={r.name}>
                <td>{r.name}</td>
                <td>{r.landmark}</td>
                <td>{r.zone === null ? "outside coverage" : `${r.zone}${r.implicit ? " (implicit)" : ""}`}</td>
                <td>{f(r.nearestKeptStationKm, 1)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <figcaption className="docs-table-caption">
        Release {p.release}. No place has a ground station within {p.matchRadiusKm} km, so these zones are not checked
        against measurement. {source}
      </figcaption>
    </figure>
  );
}

const MOON_CASES: [string, number, number][] = [
  ["Full moon, 70° up", 70, 1],
  ["Full moon, 40° up", 40, 1],
  ["Half moon, 40° up", 40, 0.5],
  ["Full moon, 20° up", 20, 1],
  ["Full moon, 10° up", 10, 1],
];
const MOON_AODS = [0, sky.AOD_REFERENCE, 0.15, 0.3, 0.6, 1];

/** Scattered moonlight for the zenith sky at sea level: moon altitude, illuminated fraction and aerosol optical depth in. */
const moonAt = (altitudeDeg: number, illumination: number, aod550: number): number =>
  sky.moonRatio({
    obsZenithDeg: 0,
    moonZenithDeg: 90 - altitudeDeg,
    separationDeg: 90 - altitudeDeg,
    phaseAngleDeg: sky.phaseAngleFromIllumination(illumination),
    kV: sky.extinctionKV(aod550, 0),
  });

/** Moonlight against aerosol optical depth: the baseline move from 0 to the reference, and the non-monotone response. */
export function AerosolMoonTable() {
  assertAstrVectors();
  return (
    <div className="docs-table-wrap">
      <table className="docs-table">
        <caption>
          Scattered moonlight b_moon in natural units for the zenith sky at sea level, computed by the port. The first column is
          the baseline before the aerosol model (optical depth 0); the second is the reference now used. Columns above{" "}
          {sky.AOD_TESTED_MAX} are outside the tested range and shown only to expose the shape of the response.
        </caption>
        <thead>
          <tr>
            <th>Moon</th>
            {MOON_AODS.map((a) => (
              <th key={a}>
                AOD {a}
                {a > sky.AOD_TESTED_MAX ? " (outside tested range)" : ""}
              </th>
            ))}
            <th>Change, 0 to {sky.AOD_REFERENCE}</th>
          </tr>
        </thead>
        <tbody>
          {MOON_CASES.map(([name, alt, illum]) => {
            const row = MOON_AODS.map((a) => moonAt(alt, illum, a));
            return (
              <tr key={name}>
                <td>{name}</td>
                {row.map((b, i) => (
                  <td key={MOON_AODS[i]}>{f(b, b < 10 ? 2 : 1)}</td>
                ))}
                <td>+{f((row[1] / row[0] - 1) * 100, 0)}%</td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

const LOSS_AODS = [0.03, 0.05, 0.1, 0.15, 0.3, 0.5, 0.6];
const LOSS_CASES: [string, number, [number, number] | null][] = [
  ["Zone 1 (r = 0.1), no moon", 0.1, null],
  ["Zone 3 (r = 0.9), no moon", 0.9, null],
  ["Zone 1, full moon 40° up", 0.1, [1, 40]],
];

/** Haze loss, and the state it leaves, against aerosol optical depth. Every cell is hourQuality with the aerosol loss. */
export function AerosolLossTable() {
  assertAstrVectors();
  const cloud = 0.1;
  const cut = sky.AOD_REFERENCE + sky.LOSS_NOTICEABLE_MAG / sky.aerosolLossMag(sky.AOD_REFERENCE + 1);
  return (
    <div className="docs-table-wrap">
      <table className="docs-table">
        <caption>
          Cloud {cloud * 100}%, zenith, sea level. Each cell is the state and the reported limiting magnitude NELM_rep, with
          the moon computed at that optical depth. Haze reaches the {sky.LOSS_NOTICEABLE_MAG} mag cut for naming a cause at an
          optical depth of {f(cut, 2)}. Rows above {sky.AOD_TESTED_MAX} are outside the tested range.
        </caption>
        <thead>
          <tr>
            <th>AOD at 550 nm</th>
            <th>Haze loss, mag</th>
            {LOSS_CASES.map(([name]) => (
              <th key={name}>{name}</th>
            ))}
          </tr>
        </thead>
        <tbody>
          {LOSS_AODS.map((a) => {
            const loss = sky.aerosolLossMag(a);
            return (
              <tr key={a}>
                <td>
                  {a}
                  {a > sky.AOD_TESTED_MAX ? " (outside tested range)" : ""}
                </td>
                <td>{f(loss, 2)}</td>
                {LOSS_CASES.map(([name, r, moon]) => {
                  const b = moon ? moonAt(moon[1], moon[0], a) : 0;
                  const h = sky.hourQuality(true, cloud, r, b, loss);
                  const state = sky.instantState(h);
                  return (
                    <td key={name}>
                      {state ? SHORT[state] : "none"}, {f(h.nelm, 2)}
                      {h.usable ? "" : ", unusable"}
                    </td>
                  );
                })}
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

/** The model's name for each adopted natural term, and the port function that gives its deviation. A term the decisions file adopts without an entry here fails the build, so a column cannot be forgotten. */
const NATURAL_COLUMNS: Record<string, { label: string; deviation: (f30: number) => number }> = {
  airglowSolarCycle: { label: "Airglow deviation", deviation: sky.deltaAirglow },
};
const NATURAL_FLUXES = [70, 129, 176];
/** The places and date the plan named; the table says why they change nothing now. */
const NATURAL_PLACES = ["Tromso", "Edinburgh", "Phoenix", "Bali", "Cape Town"];

/**
 * The natural term n for a few 30-day solar fluxes, computed by the TypeScript port. One column per term that
 * docs/data/natural/natural-term-decisions.json marks adopt, and none for a dropped term (D-21).
 */
export function NaturalSkyTable() {
  assertAstrVectors();
  const decisions: {
    enable: Record<string, boolean>;
    resolutionMag: number;
    terms: Record<string, { decision: string }>;
  } = JSON.parse(readSource("docs/data/natural/natural-term-decisions.json"));
  const adopted = Object.entries(decisions.terms)
    .filter(([, t]) => t.decision === "adopt")
    .map(([key]) => key);
  for (const key of adopted)
    if (!NATURAL_COLUMNS[key]) throw new Error(`natural-term-decisions.json adopts ${key} but NaturalSkyTable has no column for it`);
  if (decisions.enable.airglow !== sky.NATURAL_ENABLE_AIRGLOW || decisions.enable.zodiacal !== sky.NATURAL_ENABLE_ZODIACAL || decisions.enable.starlight !== sky.NATURAL_ENABLE_STARLIGHT)
    throw new Error("natural-term-decisions.json and the TypeScript port disagree on which natural terms are on");
  if (decisions.resolutionMag !== 0.13) throw new Error("natural-term-decisions.json: the resolution is no longer 0.13 mag, so the caption is stale");
  return (
    <figure className="docs-table-figure">
      <div className="docs-table-wrap" role="region" aria-label="Solar flux and natural sky brightness" tabIndex={0}>
        <table className="docs-table" aria-label="Solar flux and natural sky brightness" aria-describedby="natural-sky-table-caption">
          <thead>
            <tr>
              <th>30-day flux, sfu</th>
              {adopted.map((key) => (
                <th key={key}>{NATURAL_COLUMNS[key].label}</th>
              ))}
              <th>Natural term n</th>
              <th>Size of the term, mag</th>
              <th>Zenith brightness, mag/arcsec²</th>
            </tr>
          </thead>
          <tbody>
            {NATURAL_FLUXES.map((flux) => {
              const n = sky.naturalTerm(flux);
              const size = Math.abs(sky.GAMMA_MAG_PER_SFU * (flux - sky.F_REF));
              return (
                <tr key={flux}>
                  <td>{flux}</td>
                  {adopted.map((key) => (
                    <td key={key}>{signed(NATURAL_COLUMNS[key].deviation(flux))}</td>
                  ))}
                  <td>{f(n, 3)}</td>
                  <td>
                    {f(size, 3)}
                    {size >= decisions.resolutionMag ? " (at or above the resolution)" : " (below the resolution)"}
                  </td>
                  <td>{f(sky.sqmEffective(0, 0, 0, n), 2)}</td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
      <figcaption id="natural-sky-table-caption" className="docs-table-caption">
        Computed by the port with the airglow slope {sky.GAMMA_MAG_PER_SFU} mag per sfu and the reference flux {sky.F_REF} sfu, both{" "}
        <strong>unverified</strong> proposals. At r = 0, zenith brightness is 22.0 − 2.5 log10(n) less the SQM calibration offset.
        The resolution of the model is{" "}
        {decisions.resolutionMag} mag (a proposal), so a term below it is shown but not worth telling a user about. There is a column
        only for an adopted term: the zodiacal light and the integrated starlight are dropped and have none. Because the adopted term
        takes the flux alone, the values are the same at {NATURAL_PLACES.join(", ")} and at every hour, on 2027-01-15 or any other
        night. The values are illustrations, not validation.
      </figcaption>
    </figure>
  );
}

const mathHead = (tex: string): { __html: string } => ({ __html: katex.renderToString(tex, { throwOnError: true }) });

type AuroraReference = {
  noaaSource: string;
  noaaFetchedOn: string;
  noaaRows: { level: string; kp: string; aurora: string }[];
  rampStatus: string;
};
const auroraReference = (): AuroraReference =>
  JSON.parse(readSource("docs/data/aurora/kp-latitude-reference.json"));

const AURORA_WORDS: Record<aurora.AuroraLevel, string> = {
  likely: "Likely",
  possible: "Possible",
  unlikely: "Unlikely",
  veryUnlikely: "Very unlikely",
};

/**
 * The cited NOAA check (AUR-03). Every K_need cell is the port's value, and the build fails if it
 * disagrees with the NOAA Kp or the latitude read from the reference file's own text.
 */
export function AuroraReferenceTable() {
  assertAstrVectors();
  const ref = auroraReference();
  if (ref.rampStatus !== "provisional" && ref.rampStatus !== "cited")
    throw new Error(`kp-latitude-reference.json: ramp status ${ref.rampStatus} is neither provisional nor cited`);
  const rows = ["G2", "G3", "G4", "G5"].map((level) => {
    const row = ref.noaaRows.find((r) => r.level === level);
    if (!row) throw new Error(`kp-latitude-reference.json has no NOAA row ${level}`);
    const latitude = /typically (\d+)° geomagnetic lat/.exec(row.aurora);
    const noaaKp = /^Kp = (\d+)/.exec(row.kp);
    if (!latitude || !noaaKp) throw new Error(`kp-latitude-reference.json: cannot read latitude and Kp from ${level}`);
    const phi = Number(latitude[1]);
    const need = aurora.kNeed(phi);
    if (need !== Number(noaaKp[1])) throw new Error(`AuroraReferenceTable: K_need at ${phi}° is ${need}, NOAA ${level} says ${row.kp}`);
    return { level, noaa: row, phi, need };
  });
  return (
    <figure className="docs-table-figure">
      <div className="docs-table-wrap" role="region" aria-label="NOAA aurora thresholds" tabIndex={0}>
        <table className="docs-table" aria-label="NOAA aurora thresholds" aria-describedby="aurora-reference-table-caption">
          <thead>
            <tr>
              <th>NOAA level</th>
              <th>NOAA text</th>
              <th>Dipole latitude used, °</th>
              <th dangerouslySetInnerHTML={mathHead("K_{\\mathrm{need}}")} />
              <th>NOAA Kp</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.level}>
                <td>{r.level}</td>
                <td>{r.noaa.aurora}</td>
                <td>{r.phi}</td>
                <td>{f(r.need ?? Number.NaN, 0)}</td>
                <td>{r.noaa.kp}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <figcaption id="aurora-reference-table-caption" className="docs-table-caption">
        Source: NOAA Space Weather Scales, {ref.noaaSource}, read on {ref.noaaFetchedOn}. The threshold column is computed by the port and the build fails if it differs from the NOAA Kp. Ramp above 55° (Carbary, 2005 fit):{" "}
        {ref.rampStatus}. NOAA gives these latitudes as typical, not exact. The chance levels are Astr proposals and are not
        validated against observations.
      </figcaption>
    </figure>
  );
}

const AURORA_PLACES = ["Tromso", "Fairbanks", "Edinburgh", "Minneapolis", "Hobart"];
const AURORA_KPS = [3, 5, 7];

/**
 * The chance word for places that meet the rule, at three illustrative Kp values. Every place is read from the
 * shared eligibility vectors and the build fails if the port does not find it eligible (D-40).
 */
export function AuroraChanceTable() {
  assertAstrVectors();
  const cases: { name: string; lat: number; lon: number; eligible: boolean }[] = JSON.parse(
    readSource("test/fixtures/astr_aurora.vectors.json"),
  ).eligibility.cases;
  const places = AURORA_PLACES.map((name) => {
    const c = cases.find((x) => x.name === name);
    if (!c || !c.eligible || !aurora.eligible(c.lat, c.lon))
      throw new Error(`AuroraChanceTable: ${name} is not an eligible place in the shared vectors`);
    const phi = aurora.dipoleLatitudeDeg(c.lat, c.lon);
    const words = AURORA_KPS.map((kp) => {
      const a = aurora.assess(kp, c.lat, c.lon);
      if (!a || a.blocker !== "none") throw new Error(`AuroraChanceTable: no assessment for ${name} at Kp ${kp}`);
      return AURORA_WORDS[a.level];
    });
    return { name, phi, need: aurora.kNeed(phi), words };
  });
  return (
    <figure className="docs-table-figure">
      <div className="docs-table-wrap" role="region" aria-label="Aurora chance by place and Kp" tabIndex={0}>
        <table className="docs-table" aria-label="Aurora chance by place and Kp" aria-describedby="aurora-chance-table-caption">
          <thead>
            <tr>
              <th>Place</th>
              <th>Dipole latitude, °</th>
              <th dangerouslySetInnerHTML={mathHead("K_{\\mathrm{need}}")} />
              {AURORA_KPS.map((kp) => (
                <th key={kp}>Kp {kp}</th>
              ))}
            </tr>
          </thead>
          <tbody>
            {places.map((p) => (
              <tr key={p.name}>
                <td>{p.name}</td>
                <td>{f(Math.abs(p.phi), 1)}</td>
                <td>{f(p.need ?? Number.NaN, 2)}</td>
                {p.words.map((w, i) => (
                  <td key={AURORA_KPS[i]}>{w}</td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <figcaption id="aurora-chance-table-caption" className="docs-table-caption">
        Kp 3, 5 and 7 illustrate the level bands. They are not forecasts and not a validation, and no viewing note is applied.
        The levels are unverified proposals.
      </figcaption>
    </figure>
  );
}

type VerdictStat = {
  n: number;
  stations: number;
  regions: number;
  status?: string;
  "within0.5": number | null;
  "within1.0": number | null;
  bias: number | null;
  robustScatter: number | null;
  rmse: number | null;
};
type VerdictGate = { n: number; passed: boolean; threshold: number; value: number; signedBias?: number };
type VerdictSlice = { n: number; rmseBaseline: number; rmseFull: number; difference: number; threshold: number; failed: boolean };
type VerdictCheck = {
  preregistrationCommit: string;
  provenance: { preregistrationCommit: string };
  statistics: { A: VerdictStat; B: VerdictStat };
  bands: {
    A: { release: Record<string, VerdictStat>; measuredSqm: Record<string, VerdictStat>; notValidatedRule: { label: string; minStations: number; minRegions: number } };
    B: { release: Record<string, VerdictStat> };
  };
  gates: { assumption: string; looseness: string; verdicts: Record<string, VerdictGate> };
  adoption: { switchOff: string[]; adoptedTerms: string[] };
  pairedComparison: { rows: number; slices: Record<string, VerdictSlice> };
  exclusions: {
    acquisition: {
      setA: { reports: number; excluded: number; kept: number; byReason: Record<string, number> };
      setB: { excluded: number; kept: number; byReason: Record<string, number> };
    };
  };
};
type VerdictPrereg = { gates: { setA: { maxAbsBias: number; minShareWithin1Mag: number } } };

const vcount = (x: number): string => x.toLocaleString("en-GB");
const vnum = (x: number | null, digits = 3): string => (x === null ? "n/a" : f(x, digits));
const vsigned = (x: number | null): string => (x === null ? "n/a" : signed(x));
const vsigned4 = (x: number): string => `${x >= 0 ? "+" : ""}${f(x, 4)}`;
const vreasons = (byReason: Record<string, number>): string => {
  const parts = Object.entries(byReason)
    .filter(([, count]) => count > 0)
    .map(([reason, count]) => `${reason} ${vcount(count)}`);
  return parts.length > 0 ? parts.join(", ") : "none";
};

/**
 * The preregistered end-to-end verdict check, read from the committed results file and the committed
 * preregistration (both mirrored through the source manifest). It holds no number of its own: a gate is passed or
 * failed as the file says, a band is labelled as the file says, and the build fails when the file does not add up.
 */
export function VerdictCheckTable() {
  const r: VerdictCheck = JSON.parse(readSource("docs/data/verdict/verdict-check.json"));
  const pre: VerdictPrereg = JSON.parse(readSource("docs/data/verdict/preregistration.json"));
  const gv = r.gates.verdicts;
  const bias = gv["setA.maxAbsBias"];
  const share = gv["setA.minShareWithin1Mag"];
  const pairedAll = gv["pairedComparison.overall"];
  const pairedCause = gv["pairedComparison.causeNoneOrLight"];
  if (!bias || !share || !pairedAll || !pairedCause) throw new Error("verdict-check.json: a preregistered gate verdict is missing");
  if (r.provenance.preregistrationCommit !== r.preregistrationCommit) throw new Error("verdict-check.json: the two preregistration commits differ");
  if (pre.gates.setA.maxAbsBias !== bias.threshold || pre.gates.setA.minShareWithin1Mag !== share.threshold)
    throw new Error("verdict-check.json and preregistration.json disagree on the Set A gate thresholds");
  if (bias.passed !== (bias.value <= bias.threshold) || share.passed !== (share.value >= share.threshold) || pairedAll.passed !== (pairedAll.value <= pairedAll.threshold) || pairedCause.passed !== (pairedCause.value <= pairedCause.threshold))
    throw new Error("verdict-check.json: a gate verdict does not follow from its value and threshold");
  const xa = r.exclusions.acquisition.setA;
  const xb = r.exclusions.acquisition.setB;
  if (xa.kept + xa.excluded !== xa.reports || r.statistics.A.n !== xa.kept) throw new Error("verdict-check.json: the Set A counts do not add up");
  if (r.statistics.B.n !== xb.kept) throw new Error("verdict-check.json: the Set B count does not add up");
  const rule = r.bands.A.notValidatedRule;
  const verdict = (g: VerdictGate): string => (g.passed ? "passed" : "**failed**");
  const failed = Object.entries(gv).filter(([, g]) => !g.passed).map(([name]) => name);
  const label = (stat: VerdictStat): string => (stat.status === "validatable" ? "validatable" : `**${rule.label}**`);
  const full = r.pairedComparison.slices.overall;
  const cause = r.pairedComparison.slices.causeNoneOrLight;
  if (!full || !cause) throw new Error("verdict-check.json: a paired comparison slice is missing");
  const switchedOff = r.adoption.switchOff.length > 0 ? `Switched off: ${r.adoption.switchOff.join(", ")}.` : "No natural term was switched off, so there is no post-hoc re-run.";

  const bandRows: string[][] = [];
  const addBands = (set: string, basis: string, bands: Record<string, VerdictStat>) => {
    for (const [band, stat] of Object.entries(bands))
      bandRows.push([set, basis, band.replace("-", " to "), vcount(stat.n), vcount(stat.stations), vcount(stat.regions), vnum(stat["within1.0"]), vsigned(stat.bias), vnum(stat.rmse), label(stat)]);
  };
  addBands("A", "live release zone", r.bands.A.release);
  addBands("A", "measured SQM", r.bands.A.measuredSqm);
  addBands("B", "live release zone", r.bands.B.release);

  const setRow = (name: string, s: VerdictStat): string[] => [name, vcount(s.n), vcount(s.stations), vcount(s.regions), vnum(s["within0.5"]), vnum(s["within1.0"]), vsigned(s.bias), vnum(s.robustScatter), vnum(s.rmse)];

  return (
    <>
      <DocTable
        head={["Set", "Reports", "Stations", "Regions", "Within 0.5 mag", "Within 1.0 mag", "Bias, mag", "Robust scatter, mag", "RMSE, mag"]}
        rows={[setRow("A", r.statistics.A), setRow("B", r.statistics.B)]}
        caption={`The error is the observer's chart number minus the model's limiting magnitude. Preregistration commit ${r.preregistrationCommit}. Excluded reports, counted by reason: Set A ${vcount(xa.excluded)} of ${vcount(xa.reports)} (${vreasons(xa.byReason)}), Set B ${vcount(xb.excluded)} (${vreasons(xb.byReason)}). The inputs are archived forecasts, not observed weather. The table shows agreement and scatter, not the accuracy of any single night, and the check cannot validate aurora. Data: docs/data/verdict/verdict-check.json.`}
      />
      <DocTable
        head={["Set", "Basis", "Zones", "Reports", "Stations", "Regions", "Within 1.0 mag", "Bias, mag", "RMSE, mag", "Status"]}
        rows={bandRows}
        caption={`Band basis: the live release's zone at the place (implicit zone 1 included), never the legacy dataset's zone; Set A is also shown by the zone of its measured sky brightness. A band with fewer than ${rule.minStations} stations or ${rule.minRegions} regions is labelled ${rule.label}.`}
      />
      <DocTable
        head={["Gate", "Rule", "Reports", "Value", "Threshold", "Result"]}
        rows={[
          ["`setA.minShareWithin1Mag`", "Set A, cause none or light: share within 1.0 mag, at least", vcount(share.n), vnum(share.value), vnum(share.threshold, 2), verdict(share)],
          ["`setA.maxAbsBias`", "Set A, cause none or light: absolute bias, at most", vcount(bias.n), `${vnum(bias.value)} (signed ${vsigned(bias.signedBias ?? null)})`, vnum(bias.threshold, 2), verdict(bias)],
          ["`pairedComparison.overall`", `RMSE of the full model ${vnum(full.rmseFull, 4)} minus the Phase 13 baseline ${vnum(full.rmseBaseline, 4)}, not above the margin`, vcount(pairedAll.n), vsigned4(pairedAll.value), vnum(pairedAll.threshold, 4), verdict(pairedAll)],
          ["`pairedComparison.causeNoneOrLight`", `The same on cause none or light: ${vnum(cause.rmseFull, 4)} minus ${vnum(cause.rmseBaseline, 4)}`, vcount(pairedCause.n), vsigned4(pairedCause.value), vnum(pairedCause.threshold, 4), verdict(pairedCause)],
          ["Set B", "Reported only, no gate", vcount(r.statistics.B.n), "", "", "not gated"],
        ]}
        caption={`${failed.length > 0 ? `Not met: ${failed.join(", ")}. A gate that is not met is published as a measured limit and was never changed afterwards.` : "Every preregistered gate was met."} ${switchedOff} ${r.gates.assumption}. ${r.gates.looseness}`}
      />
    </>
  );
}
