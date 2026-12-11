import katex from "katex";
import { readSource } from "@/lib/source";
import { assertAstrVectors } from "@/lib/sky-vectors";
import * as zone from "@/lib/astr-zone";
import * as sky from "@/lib/astr-sky";
import impact from "../../../../content/data/zone-impact.json";
import { DocTable } from "@/components/docs/documentation";

const f = (x: number, d = 2): string => x.toFixed(d);
const fmt = (n: number): string => n.toLocaleString("en-GB");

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

export function LegacyBridgeTable() {
  assertAstrVectors();
  return (
    <div className="docs-table-wrap">
      <table className="docs-table">
        <caption>
          The legacy chain converts radiance R to a ratio with r = (1 + 2R)^0.68 - 1. The ladder edge is shown as the
          radiance at which that chain reaches it.
        </caption>
        <thead>
          <tr>
            <th>Zone starts</th>
            <th>Legacy threshold R</th>
            <th>Legacy implied r</th>
            <th>Ladder edge r</th>
            <th>Ladder edge as R</th>
            <th>Legacy / ladder</th>
          </tr>
        </thead>
        <tbody>
          {zone.EDGES.map((edge, i) => {
            const [threshold, z] = [...zone.LEGACY_THRESHOLDS].reverse()[i];
            const implied = zone.legacyRatioFromRadiance(threshold);
            return (
              <tr key={z}>
                <td>{z}</td>
                <td>{threshold}</td>
                <td>{f(implied)}</td>
                <td>{edge}</td>
                <td>{f(zone.legacyRadianceFromRatio(edge), 3)}</td>
                <td>{f(implied / edge)}</td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

export function ZoneImpactTable() {
  const m = impact.matrix as number[][];
  const total = impact.records;
  const same = m.reduce((n, row, i) => n + row[i], 0);
  const up = m.reduce((n, row, i) => n + row.reduce((a, v, j) => (j > i ? a + v : a), 0), 0);
  const down = m.reduce((n, row, i) => n + row.reduce((a, v, j) => (j < i ? a + v : a), 0), 0);
  if (m.flat().reduce((a, b) => a + b, 0) !== total) throw new Error("zone-impact.json does not sum to its record count");
  return (
    <>
      <ul>
        <li>
          <strong>{f((same / total) * 100, 1)}%</strong> of {fmt(total)} stored cells keep their zone.
        </li>
        <li>
          <strong>{f(((total - same) / total) * 100, 1)}%</strong> ({fmt(total - same)}) move by exactly one zone:{" "}
          {fmt(up)} up and {fmt(down)} down. None moves by more.
        </li>
      </ul>
      <div className="docs-table-wrap">
        <table className="docs-table">
          <caption>{impact.provenance}</caption>
          <thead>
            <tr>
              <th>Stored zone</th>
              <th>Cells</th>
              <th>Move down one</th>
              <th>Stay</th>
              <th>Move up one</th>
            </tr>
          </thead>
          <tbody>
            {m.map((row, i) => {
              const n = row.reduce((a, b) => a + b, 0);
              if (n === 0) return null;
              return (
                <tr key={i}>
                  <td>{i + 1}</td>
                  <td>{fmt(n)}</td>
                  <td>{fmt(i > 0 ? row[i - 1] : 0)}</td>
                  <td>{fmt(row[i])}</td>
                  <td>{fmt(i < 8 ? row[i + 1] : 0)}</td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
    </>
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
                const sqm = sky.sqmEffective(r, b);
                return (
                  <td key={moon}>
                    {SHORT[sky.skyState(cloud, r, r + b)]} ({f(sqm, 1)}, {f(zone.nelmFromSqm(sqm), 1)})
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

import validation from "../../../../content/data/validation-25.json";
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

export function ValidationTable() {
  const rows = validation.rows;
  const pass = rows.filter((r) => r.expected === r.got).length;
  if (rows.length !== 25) throw new Error("validation-25.json must have 25 rows");
  return (
    <div className="docs-table-wrap">
      <table className="docs-table">
        <caption>
          Historical legacy run of 2026-06-14, not the active release and not accuracy: {pass} of {rows.length} matched an
          expectation derived from the Lorenz atlas, which is model output. {validation.provenance}
        </caption>
        <thead>
          <tr>
            <th>Place</th>
            <th>Expected</th>
            <th>Stored</th>
            <th>Radiance</th>
            <th>Ladder zone</th>
            <th>Note</th>
          </tr>
        </thead>
        <tbody>
          {rows.map((r) => (
            <tr key={r.name}>
              <td>{r.name}</td>
              <td>{r.expected}</td>
              <td>{r.got}</td>
              <td>{r.radiance === null ? "none" : r.radiance}</td>
              <td>{r.radiance === null ? 1 : zone.zoneFromRatio(zone.legacyRatioFromRadiance(r.radiance))}</td>
              <td>{r.expected === r.got ? "" : (r.cause ?? "")}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

import calibration from "../../../../content/data/zone-calibration.json";
import recheck from "../../../../content/data/zone-recheck-25.json";

type Scores = { n: number; nGroups: number; bias: number; mae: number; rmse: number; exact: number; withinOne: number };

const signed = (x: number): string => `${x >= 0 ? "+" : ""}${f(x, 3)}`;
const pct = (x: number): string => `${f(x * 100, 1)}%`;
const scoreCells = (s: Pick<Scores, "bias" | "rmse" | "exact" | "withinOne">): string[] => [
  signed(s.bias),
  f(s.rmse, 3),
  pct(s.exact),
  pct(s.withinOne),
];

/** The calibration of the active zone release, read from content/data/zone-calibration.json. Fails the build when the file does not add up. */
export function ZoneCalibrationTable({
  part,
  provenance = false,
}: {
  part: "feasibility" | "heldOut" | "strata" | "limits" | "steps" | "reference";
  /** Print the full provenance. Once per page is enough; the other tables print a short source line. */
  provenance?: boolean;
}) {
  const c = calibration;
  const strataTotal = c.strata.reduce((n, s) => n + s.candidate.n, 0);
  if (strataTotal !== c.allScored.candidate.n || c.strata.some((s) => s.candidate.n !== s.legacy.n))
    throw new Error("zone-calibration.json: stratum station counts do not sum to the scored total");
  const bandTotal = c.feasibility.bands.reduce((n, b) => n + b.stations, 0);
  if (bandTotal !== c.feasibility.stations) throw new Error("zone-calibration.json: feasibility bands do not sum to the station count");
  if (c.heldOut.candidate.n !== c.measuredLimits.n || c.heldOut.legacy.n !== c.measuredLimits.n)
    throw new Error("zone-calibration.json: the held-out result and the measured limits use different station sets");
  const short = (x: { path: string; sha256: string }): string => `${x.path.split("/").pop()} (SHA-256 ${x.sha256.slice(0, 8)}…)`;
  const source = provenance
    ? `Data: content/data/zone-calibration.json. ${c.provenance}`
    : `Data: content/data/zone-calibration.json, from ${short(c.sources.calibrationReport)} and ${short(c.sources.evaluation)}.`;

  if (part === "feasibility")
    return (
      <DocTable
        head={["Band (zones)", "Stations", "Qualifying regions", "Status"]}
        rows={c.feasibility.bands.map((b) => [b.band, String(b.stations), String(b.qualifyingRegions), b.status === "validatable" ? "validatable" : "**not validated**"])}
        caption={`${c.feasibility.stations} stations in ${c.feasibility.independentGroups} independent groups. A band is validatable with at least ${c.feasibility.thresholds.stationsPerBand} stations in at least ${c.feasibility.thresholds.regionsPerBand} regions, each with ${c.feasibility.thresholds.stationsPerRegionBand} or more. ${source}`}
      />
    );
  if (part === "heldOut")
    return (
      <DocTable
        head={["Chain", "Bias, mag/arcsec²", "MAE", "RMSE", "Exact zone", "Within one zone"]}
        rows={[
          ["Calibrated candidate", signed(c.heldOut.candidate.bias), f(c.heldOut.candidate.mae, 3), ...scoreCells(c.heldOut.candidate).slice(1)],
          ["Shipped legacy release, same stations", signed(c.heldOut.legacy.bias), f(c.heldOut.legacy.mae, 3), ...scoreCells(c.heldOut.legacy).slice(1)],
        ]}
        caption={`Leave-one-region-out, pooled out-of-fold predictions on ${c.heldOut.candidate.n} held-out stations in ${c.heldOut.candidate.nGroups} groups (bands 1–6). Targets set before the candidate ran: bias within ${c.adoption.targets.absBias}, RMSE at most ${c.adoption.targets.rmse}. ${source}`}
      />
    );
  if (part === "strata")
    return (
      <DocTable
        head={["Region", "Band", "Stations", "Groups", "Candidate bias", "Candidate RMSE", "Legacy bias", "Legacy RMSE"]}
        rows={c.strata.map((s) => [
          s.region,
          s.band,
          String(s.candidate.n),
          String(s.candidate.nGroups),
          signed(s.candidate.bias),
          f(s.candidate.rmse, 3),
          signed(s.legacy.bias),
          f(s.legacy.rmse, 3),
        ])}
        caption={`Every scored station (${strataTotal}, the stratum counts sum to it), by region and band, all Globe at Night SQM. Strata with one or two stations are shown but carry no weight on their own. ${source}`}
      />
    );
  if (part === "limits")
    return (
      <DocTable
        head={["Measure", "Value", "95% group bootstrap"]}
        rows={c.measuredLimits.rows.map((row) => {
          const share = row.measure === "exact" || row.measure === "withinOne";
          const show = (x: number): string => (share ? pct(x) : row.measure === "bias" ? signed(x) : f(x, 3));
          const name: Record<string, string> = { bias: "Bias, mag/arcsec²", mae: "MAE", rmse: "RMSE", exact: "Exact zone", withinOne: "Within one zone" };
          return [name[row.measure], show(row.value), `${show(row.interval95[0])} to ${show(row.interval95[1])}`];
        })}
        caption={`${c.measuredLimits.field}, ${c.measuredLimits.n} held-out stations in ${c.measuredLimits.nGroups} groups, on the ${c.source.year} input. ${c.measuredLimits.meetsTargets ? "Meets" : "Does not meet"} the targets; bands ${c.measuredLimits.notValidatedBands.join(", ")} not validated. ${source}`}
      />
    );
  if (part === "steps")
    return (
      <DocTable
        head={["Step", "Change", "Bias", "RMSE", "Exact", "Within one", "Zones changed (of 130)"]}
        rows={c.decomposition.map((s) =>
          s.status === "measured" && s.bias !== undefined && s.rmse !== undefined && s.exact !== undefined && s.withinOne !== undefined
            ? [s.step, s.change, ...scoreCells({ bias: s.bias, rmse: s.rmse, exact: s.exact, withinOne: s.withinOne }), s.zonesChangedFromPrevious === undefined ? "start point" : String(s.zonesChangedFromPrevious)]
            : [s.step, s.change, "**not run**", "", "", "", s.reason ?? ""],
        )}
        caption={`Each step changes one thing, measured on the same held-out stations. ${c.preregistrationDeviation.attribution} ${source}`}
      />
    );
  return (
    <DocTable
      head={["Slice", "Matched groups", "Mean shift, mag/arcsec²", "Status"]}
      rows={c.referenceAtmosphere.sensitivity.map((s) => [s.slice, String(s.matchedGroups), signed(s.meanShift), s.status])}
      caption={`Reference atmosphere: ${c.referenceAtmosphere.name}, extinction ${c.referenceAtmosphere.kV} mag per airmass. Each slice is compared with the primary clean-air screen. ${source}`}
    />
  );
}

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

type RecheckRelease = { coverage: string; zone: number | null; ladderZone: number | null; implicit: boolean };

/** The 25-place recheck of the active release, read from content/data/zone-recheck-25.json. Fails the build when the file does not add up. */
export function ZoneRecheckTable({
  part = "places",
  provenance = false,
}: {
  part?: "places" | "failures" | "atlas";
  /** Print the full provenance. Once per page is enough; the other tables print a short source line. */
  provenance?: boolean;
}) {
  const rc = recheck;
  const [active, previous] = rc.releases;
  if (rc.rows.length !== 25) throw new Error("zone-recheck-25.json must have 25 rows");
  for (const a of rc.accuracy) {
    const count = (kind: string): number => rc.rows.filter((r) => r.kind === kind).length;
    if (a.measuredCities !== count("measured") || a.atlasOnlyCities !== count("atlas-only") || a.noDataCities !== count("no-data"))
      throw new Error(`zone-recheck-25.json: the ${a.releaseId} accuracy counts disagree with the rows`);
  }
  const source = provenance
    ? `Data: content/data/zone-recheck-25.json. ${rc.provenance}`
    : `Data: content/data/zone-recheck-25.json, from recheck-25.json (SHA-256 ${rc.source.sha256.slice(0, 8)}…).`;
  const zoneOf = (r: RecheckRelease): string => (r.coverage === "outside" ? "outside coverage" : `${r.ladderZone}${r.implicit ? " (implicit)" : ""}`);

  if (part === "failures")
    return (
      <DocTable
        head={["Place", active, previous, "Atlas (comparison)", "Outcome", "Tag"]}
        rows={rc.historicalFailures.map((h) => [
          h.name,
          String(h.zones[active as keyof typeof h.zones]),
          String(h.zones[previous as keyof typeof h.zones]),
          String(h.atlasComparisonZone),
          h.outcome === "fixed" ? "fixed" : "limit",
          h.failureTag,
        ])}
        caption={`The three places the legacy run missed. None has a kept ground station within ${rc.match.radiusKm} km, so no outcome here is an accuracy claim. ${source}`}
      />
    );
  if (part === "atlas")
    return (
      <DocTable
        head={["Release", "Places inside coverage", "Same zone as the atlas", "Within one zone"]}
        rows={rc.atlasComparison.releases.map((r) => [r.releaseId, String(r.places), String(r.sameZone), String(r.withinOneZone)])}
        caption={`${rc.atlasComparison.note} ${source}`}
      />
    );
  const measured = rc.accuracy.find((a) => a.releaseId === rc.releaseUnderTest);
  return (
    <DocTable
      head={["Place", "Kind", "Nearest kept station, km", active, previous, "Atlas (comparison)", "Tag"]}
      rows={rc.rows.map((r) => [
        r.name,
        r.kind,
        r.nearestKeptStationKm === null ? "none" : f(r.nearestKeptStationKm, 1),
        zoneOf(r.releases[active as keyof typeof r.releases]),
        zoneOf(r.releases[previous as keyof typeof r.releases]),
        r.atlasComparisonZone === null ? "none" : String(r.atlasComparisonZone),
        r.failureTag ?? "",
      ])}
      caption={`${measured?.measuredCities ?? 0} measured, ${measured?.atlasOnlyCities ?? 0} atlas-only, ${measured?.noDataCities ?? 0} no data. ${measured?.note ?? ""} Zones are on the common astr-nine ladder. ${source}`}
    />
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
          Cloud {cloud * 100}%, zenith, sea level. Each cell is the state and the effective limiting magnitude NELM_eff, with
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
