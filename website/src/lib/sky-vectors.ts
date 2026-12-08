import { readSource } from "./source";
import * as zone from "./astr-zone";
import * as sky from "./astr-sky";

type J = Record<string, any>; // eslint-disable-line @typescript-eslint/no-explicit-any
const close = (a: number, b: number, tol: number, what: string): void => {
  if (!(Math.abs(a - b) <= tol)) throw new Error(`Vector mismatch in ${what}: got ${a}, expected ${b}`);
};
const eq = (a: unknown, b: unknown, what: string): void => {
  if (a !== b) throw new Error(`Vector mismatch in ${what}: got ${String(a)}, expected ${String(b)}`);
};

let checked = false;

/**
 * Holds the TypeScript ports to the same test vectors that scripts/test_astr_zone.py, scripts/test_astr_sky.py
 * and the Dart tests run. Called while rendering the pages, so a disagreement fails the build.
 */
export function assertAstrVectors(): void {
  if (checked) return;
  const z: J = JSON.parse(readSource("test/fixtures/astr_zone_scale.vectors.json"));
  const s: J = JSON.parse(readSource("test/fixtures/astr_sky_model.vectors.json"));

  zone.EDGES.forEach((e, i) => eq(e, z.edges[i], `zone edge ${i}`));
  for (const c of z.ratio_to_zone) eq(zone.zoneFromRatio(c.r), c.zone, `zone(${c.r})`);
  for (const c of z.ratio_to_sqm.cases) close(zone.sqmFromRatio(c.r), c.sqm, z.ratio_to_sqm.tolerance, "sqm");
  for (const c of z.sqm_to_ratio.cases) close(zone.ratioFromSqm(c.sqm), c.r, z.sqm_to_ratio.tolerance, "ratio");
  for (const c of z.sqm_to_nelm.cases) close(zone.nelmFromSqm(c.sqm), c.nelm, z.sqm_to_nelm.tolerance, "nelm");
  for (const c of z.artificial_ucd.cases) close(zone.artificialUcdFromRatio(c.r), c.ucd, z.artificial_ucd.tolerance, "ucd");
  for (const c of z.legacy.cases) {
    eq(zone.legacyZoneFromRadiance(c.radiance), c.legacy_zone, `legacy zone(${c.radiance})`);
    close(zone.legacyRatioFromRadiance(c.radiance), c.ratio, z.legacy.tolerance, "legacy ratio");
    eq(zone.zoneFromRatio(zone.legacyRatioFromRadiance(c.radiance)), c.ladder_zone, `ladder zone(${c.radiance})`);
  }

  const a = s.anchor;
  close(
    sky.moonBrightnessV({ obsZenithDeg: a.obs_zenith, moonZenithDeg: a.moon_zenith, separationDeg: a.separation, phaseAngleDeg: a.phase_angle, kV: a.k_v }),
    a.v,
    a.tolerance,
    "Krisciunas & Schaefer anchor",
  );
  const geometry = (c: J): sky.MoonGeometry => ({
    obsZenithDeg: c.obs_zenith, moonZenithDeg: c.moon_zenith, separationDeg: c.separation, phaseAngleDeg: c.phase_angle, kV: c.k_v,
  });
  for (const c of s.scattering_airmass.cases) close(sky.scatteringAirmass(c.zenith), c.x, s.scattering_airmass.tolerance, "airmass");
  for (const c of s.phase_angle_from_illumination.cases) close(sky.phaseAngleFromIllumination(c.illumination), c.degrees, s.phase_angle_from_illumination.tolerance, "phase angle");
  for (const c of s.pressure_ratio.cases) close(sky.pressureRatio(c.elevation_m), c.ratio, s.pressure_ratio.tolerance, "pressure");
  for (const c of s.extinction_k_v.cases) close(sky.extinctionKV(c.aod550, c.elevation_m), c.k, s.extinction_k_v.tolerance, "extinction");
  for (const c of s.moon_brightness_v.cases) close(sky.moonBrightnessV(geometry(c)), c.v, s.moon_brightness_v.tolerance, "moon V");
  for (const c of s.moon_ratio.cases) close(sky.moonRatio(geometry(c)), c.ratio, s.moon_ratio.tolerance, "moon ratio");
  for (const c of s.angular_separation.cases) close(sky.angularSeparationDeg(c.alt1, c.az1, c.alt2, c.az2), c.degrees, s.angular_separation.tolerance, "separation");
  for (const c of s.sqm_effective.cases) close(sky.sqmEffective(c.r_art, c.b_moon), c.sqm, s.sqm_effective.tolerance, "sqm_eff");
  for (const c of s.relative_star_count.cases) close(sky.relativeStarCount(c.nelm), c.relative, s.relative_star_count.tolerance, "star count");
  for (const c of s.sky_state) eq(sky.skyState(c.cloud, c.r_art, c.r_eff), c.state, `state(${c.cloud},${c.r_art},${c.r_eff})`);
  for (const c of s.night_state.cases) {
    const hours = c.hours.map((h: [boolean, number, number, number]) => sky.hourQuality(...h));
    const res = sky.nightState(hours);
    eq(res ? res.state : null, c.state, `night: ${c.name}`);
    eq(JSON.stringify(res?.window ?? null), JSON.stringify(c.window), `window: ${c.name}`);
  }
  for (const c of s.best_window.cases) {
    const hours = c.hours.map((h: [boolean, number, number, number]) => sky.hourQuality(...h));
    eq(JSON.stringify(sky.bestWindow(hours)), JSON.stringify(c.window), `best window: ${c.name}`);
  }
  for (const c of s.instant_state) eq(sky.instantState(sky.hourQuality(...(c.hour as [boolean, number, number, number]))), c.state, "instant");
  for (const c of s.why.cases) {
    const w = sky.why(c.cloud, c.r_art, c.r_eff);
    eq(w.primary, c.primary, "why");
    close(w.lightLoss, c.light_loss, s.why.tolerance, "light loss");
    close(w.moonLoss, c.moon_loss, s.why.tolerance, "moon loss");
  }
  for (const c of s.moon_hours.cases) eq(JSON.stringify(sky.moonHours(c.dark, c.moon_altitude)), JSON.stringify([c.up, c.down]), "moon hours");

  // Aerosols (AOD at 550 nm): the same cases Python (AerosolModelTest) and Dart run.
  eq(sky.AOD_REFERENCE, s.aerosol_constants.aod_reference, "aerosol constant aod_reference");
  eq(sky.AOD_TESTED_MAX, s.aerosol_constants.aod_tested_max, "aerosol constant aod_tested_max");
  for (const c of s.aerosol_loss_mag.cases) close(sky.aerosolLossMag(c.aod550), c.loss, s.aerosol_loss_mag.tolerance, `aerosol loss(${c.aod550})`);
  eq(sky.aerosolLossMag(0.03), 0, "aerosol loss below the reference");
  eq(sky.aerosolLossMag(0.05), 0, "aerosol loss at the reference");
  eq(sky.aerosolLossMag(-1), 0, "aerosol loss for a negative AOD");
  for (const c of s.sqm_from_nelm.cases) close(sky.sqmFromNelm(c.nelm), c.sqm, s.sqm_from_nelm.tolerance, `sqm from nelm(${c.nelm})`);
  for (const q of s.sqm_from_nelm.round_trip.sqm) close(sky.sqmFromNelm(zone.nelmFromSqm(q)), q, s.sqm_from_nelm.round_trip.tolerance, `sqm round trip(${q})`);
  for (const c of s.extinction_k_v_aerosol.cases) close(sky.extinctionKV(c.aod550, c.elevation_m), c.k, s.extinction_k_v_aerosol.tolerance, `extinction with aerosol(${c.aod550}, ${c.elevation_m})`);
  const iac: J = s.iac_check;
  eq(String(iac.description).includes("clear sky only"), true, "iac_check states clear sky only");
  eq(String(iac.description).includes("0.130"), true, "iac_check cites the measured 0.130");
  close(sky.extinctionKV(iac.aod550, iac.elevation_m), iac.measured_k, iac.tolerance, "IAC extinction check");
  eq(sky.aerosolInTestedRange(0.5), true, "tested range at its limit");
  eq(sky.aerosolInTestedRange(0.51), false, "tested range above its limit");
  for (const c of s.aerosol_hours.cases) {
    const h = sky.hourQuality(c.dark, c.cloud, c.r_art, c.b_moon, sky.aerosolLossMag(c.aod550));
    const e = c.expected;
    close(h.aerosolLoss, e.aerosol_loss, s.aerosol_hours.tolerance, `aerosol hour loss: ${c.name}`);
    close(h.nelm, e.nelm, s.aerosol_hours.tolerance, `aerosol hour nelm: ${c.name}`);
    close(h.rEq, e.r_eq, s.aerosol_hours.tolerance, `aerosol hour r_eq: ${c.name}`);
    eq(h.usable, e.usable, `aerosol hour usable: ${c.name}`);
    eq(sky.instantState(h), e.state, `aerosol hour state: ${c.name}`);
    if (c.same_as_no_aerosol) eq(JSON.stringify(h), JSON.stringify(sky.hourQuality(c.dark, c.cloud, c.r_art, c.b_moon)), `aerosol hour equals no aerosol: ${c.name}`);
  }
  const moonRows: J[] = s.aerosol_moon_sensitivity.rows;
  for (const r of moonRows) {
    const k = sky.extinctionKV(r.aod550, r.elevation_m);
    close(sky.moonRatio({ obsZenithDeg: 0, moonZenithDeg: r.moon_zenith, separationDeg: r.moon_zenith, phaseAngleDeg: r.phase_angle, kV: k }), r.b_moon, s.aerosol_moon_sensitivity.tolerance, `moon sensitivity ${JSON.stringify(r)}`);
  }
  for (const series of s.aerosol_moon_sensitivity.non_monotone_series) {
    const values = moonRows
      .filter((r) => r.moon_zenith === series.moon_zenith && r.phase_angle === series.phase_angle)
      .sort((a, b) => a.aod550 - b.aod550)
      .map((r) => r.b_moon as number);
    const steps = values.slice(1).map((v, i) => v - values[i]);
    eq(steps.some((d) => d > 0), true, "moon response rises with AOD at first");
    eq(steps.some((d) => d < 0), true, "moon response then falls with AOD");
  }
  for (const c of s.aerosol_why.cases) {
    const w = sky.why(c.cloud, c.r_art, c.r_eff, c.aerosol_loss, c.r_eq);
    eq(w.primary, c.primary, `aerosol why: ${c.name}`);
    close(w.lightLoss, c.light_loss, s.aerosol_why.tolerance, `aerosol light loss: ${c.name}`);
    close(w.moonLoss, c.moon_loss, s.aerosol_why.tolerance, `aerosol moon loss: ${c.name}`);
    close(w.hazeLoss, c.haze_loss, s.aerosol_why.tolerance, `aerosol haze loss: ${c.name}`);
  }
  eq(sky.why(0.1, 0, 20).primary, "moon", "why without aerosol arguments");
  eq(sky.why(0.1, 0, 20).hazeLoss, 0, "why without aerosol arguments has no haze loss");
  for (const c of s.aerosol_night_state.cases) {
    const hours = c.hours.map((h: J) => sky.hourQuality(h.dark, h.cloud, h.r_art, h.b_moon, sky.aerosolLossMag(h.aod550)));
    const res = sky.nightState(hours);
    eq(res ? res.state : null, c.state, `aerosol night: ${c.name}`);
    eq(JSON.stringify(res?.window ?? null), JSON.stringify(c.window), `aerosol window: ${c.name}`);
  }
  checked = true;
}
