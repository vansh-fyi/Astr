import { readSource } from "./source";
import * as zone from "./astr-zone";
import * as sky from "./astr-sky";
import * as aurora from "./astr-aurora";

type J = Record<string, any>; // eslint-disable-line @typescript-eslint/no-explicit-any
const close = (a: number, b: number, tol: number, what: string): void => {
  if (!(Math.abs(a - b) <= tol)) throw new Error(`Vector mismatch in ${what}: got ${a}, expected ${b}`);
};
const eq = (a: unknown, b: unknown, what: string): void => {
  if (a !== b) throw new Error(`Vector mismatch in ${what}: got ${String(a)}, expected ${String(b)}`);
};
const vectorNumber = (value: number | string): number => typeof value === "string" ? Number(value) : value;
const optionalVectorNumber = (value?: number | string | null): number | null =>
  value == null ? null : vectorNumber(value);
const auroraViewing = (c: J): aurora.AuroraViewing => ({
  sunAltitudeDeg: optionalVectorNumber(c.sun_altitude_deg),
  cloudFraction: optionalVectorNumber(c.cloud_fraction),
  moonAltitudeDeg: optionalVectorNumber(c.moon_altitude_deg),
  moonIllumination: optionalVectorNumber(c.moon_illumination),
  zone: optionalVectorNumber(c.zone),
});

let checked = false;

/**
 * Holds the TypeScript ports to the same test vectors as the Python and Dart tests.
 * Called while rendering the pages, so a disagreement fails the build.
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

  // Natural sky (Phase 14.1): the solar-cycle airglow term, the same cases Python (NaturalTermTest) and Dart run.
  const nc: J = s.natural_constants;
  eq(sky.GAMMA_MAG_PER_SFU, nc.gamma_mag_per_sfu, "natural constant gamma_mag_per_sfu");
  eq(sky.F_REF, nc.f_ref, "natural constant f_ref");
  eq(sky.NATURAL_MIN, nc.natural_min, "natural constant natural_min");
  eq(sky.NATURAL_ENABLE_AIRGLOW, nc.enable_airglow, "natural constant enable_airglow");
  eq(sky.NATURAL_ENABLE_ZODIACAL, nc.enable_zodiacal, "natural constant enable_zodiacal");
  eq(sky.NATURAL_ENABLE_STARLIGHT, nc.enable_starlight, "natural constant enable_starlight");
  eq(nc.resolvable_mag, 0.13, "natural constant resolvable_mag");
  for (const word of ["Patat 2008", "Noll 2012", "unverified", "0.1304"]) eq(String(nc.description).includes(word), true, `natural_constants cites ${word}`);
  for (const c of s.natural_airglow.cases) {
    close(sky.deltaAirglow(c.f30), c.delta, s.natural_airglow.tolerance, `airglow delta(${c.f30})`);
    close(sky.naturalTerm(c.f30), c.natural, s.natural_airglow.tolerance, `natural term(${c.f30})`);
    if (c.same_as_no_natural) {
      eq(sky.deltaAirglow(c.f30), 0, `airglow delta at the reference flux(${c.f30})`);
      eq(sky.naturalTerm(c.f30), 1, `natural term at the reference flux(${c.f30})`);
    }
  }
  eq(sky.naturalTerm(), 1, "natural term with no flux");
  eq(sky.naturalTerm(null), 1, "natural term with a null flux");
  eq(sky.naturalTerm(Number.NaN), 1, "natural term with a NaN flux is the reference, never zero flux");
  eq(sky.naturalTerm(Number.POSITIVE_INFINITY), 1, "natural term with an infinite flux is the reference");
  eq(sky.naturalTerm(-1000), sky.NATURAL_MIN, "natural term floor");
  const naturalHour = (c: J, withNatural: boolean): sky.SkyHour => {
    const loss = c.aod550 === null ? 0 : sky.aerosolLossMag(c.aod550);
    return withNatural ? sky.hourQuality(c.dark, c.cloud, c.r_art, c.b_moon, loss, c.natural) : sky.hourQuality(c.dark, c.cloud, c.r_art, c.b_moon, loss);
  };
  for (const c of s.natural_hours.cases) {
    const h = naturalHour(c, true);
    const e = c.expected;
    const tol = s.natural_hours.tolerance;
    close(h.sqm, e.sqm, tol, `natural hour sqm: ${c.name}`);
    close(h.nelm, e.nelm, tol, `natural hour nelm: ${c.name}`);
    close(h.rEq, e.r_eq, tol, `natural hour r_eq: ${c.name}`);
    eq(h.usable, e.usable, `natural hour usable: ${c.name}`);
    eq(h.natural, c.natural, `natural hour natural: ${c.name}`);
    eq(sky.instantState(h), e.state, `natural hour state: ${c.name}`);
    if (c.same_as_no_natural) eq(JSON.stringify(h), JSON.stringify(naturalHour(c, false)), `natural hour equals no natural: ${c.name}`);
  }
  for (const c of s.natural_hours.window_cases) {
    const hours = c.hours.map((h: J) => sky.hourQuality(h.dark, h.cloud, h.r_art, h.b_moon, h.aod550 === null ? 0 : sky.aerosolLossMag(h.aod550), c.natural));
    eq(JSON.stringify(sky.bestWindow(hours)), JSON.stringify(c.best_window), `natural best window: ${c.name}`);
    const res = sky.nightState(hours);
    eq(res ? res.state : null, c.state, `natural night: ${c.name}`);
    eq(JSON.stringify(res?.window ?? null), JSON.stringify(c.window), `natural window: ${c.name}`);
  }
  eq(
    JSON.stringify(s.natural_hours.window_cases.find((c: J) => String(c.name).includes("equal-utility"))?.best_window),
    JSON.stringify([0, 3]),
    "equal-utility windows keep the earlier one",
  );
  eq(JSON.stringify(sky.hourQuality(true, 0.1, 0.9, 0.3)), JSON.stringify(sky.hourQuality(true, 0.1, 0.9, 0.3, 0, 1)), "omitted natural is the natural 1 hour");
  // The hour keys carry the calibrated ratios, so r_eq is exactly their sum (the calibrated twin of r_art + b_moon).
  const omitted = sky.hourQuality(true, 0.1, 0.9, 0.3);
  eq(omitted.rEq, omitted.rArt + omitted.bMoon, "omitted natural leaves r_eq exactly the calibrated r_art + b_moon");
  eq(sky.sqmEffective(0.9, 0.3), sky.sqmEffective(0.9, 0.3, 0, 1), "omitted natural leaves sqm_eff unchanged");
  for (const c of s.natural_why.cases) {
    const w = sky.why(c.cloud, c.r_art, c.r_eff, c.aerosol_loss, c.r_eq, c.natural);
    eq(w.primary, c.primary, `natural why: ${c.name}`);
    close(w.lightLoss, c.light_loss, s.natural_why.tolerance, `natural light loss: ${c.name}`);
    close(w.moonLoss, c.moon_loss, s.natural_why.tolerance, `natural moon loss: ${c.name}`);
    close(w.hazeLoss, c.haze_loss, s.natural_why.tolerance, `natural haze loss: ${c.name}`);
  }

  // Calibration (2026-12-13): the switch, the two offsets, the calibrated ratios and hours, the same cases Python
  // (CalibrationTest) and Dart run. The existing sections above already hold the regenerated expectations.
  const cc: J = s.calibration_constants;
  eq(sky.CALIBRATION_ENABLED, cc.enabled, "calibration constant enabled");
  eq(sky.SQM_OFFSET_MAG, cc.sqm_offset_mag, "calibration constant sqm_offset_mag");
  eq(sky.CHART_OFFSET_MAG, cc.chart_offset_mag, "calibration constant chart_offset_mag");
  close(sky.sqmBrightnessFactor(), cc.brightness_factor, cc.tolerance, "calibration brightness factor");
  for (const word of ["calibration", "not a physical explanation"]) eq(String(cc.description).includes(word), true, `calibration_constants says ${word}`);
  for (const c of s.calibration_ratios.cases) {
    const [ra, bb] = sky.calibratedRatios(c.r_art, c.b_moon, c.natural);
    close(ra, c.calibrated_r_art, s.calibration_ratios.tolerance, `calibrated r_art: ${JSON.stringify(c)}`);
    close(bb, c.calibrated_b_moon, s.calibration_ratios.tolerance, `calibrated b_moon: ${JSON.stringify(c)}`);
  }
  const changedZones: Record<number, [string, string]> = {};
  for (const c of s.calibration_zone_states.cases) {
    const [ra, bb] = sky.calibratedRatios(c.r, 0);
    close(ra, c.calibrated_r, s.calibration_zone_states.tolerance, `calibrated zone ratio: zone ${c.zone}`);
    const on = sky.skyState(0.1, ra, ra + bb);
    const off = sky.skyState(0.1, c.r, c.r);
    eq(on, c.state_on, `calibration zone ${c.zone} state with the calibration`);
    eq(off, c.state_off, `calibration zone ${c.zone} state without it`);
    eq(sky.instantState(sky.hourQuality(true, 0.1, c.r, 0)), on, `calibration zone ${c.zone} hour state`);
    if (on !== off) changedZones[c.zone] = [off, on];
  }
  eq(JSON.stringify(changedZones), JSON.stringify({ 3: ["milkyWayVisible", "starrySkies"], 5: ["starrySkies", "planetsVisible"] }), "only zones 3 and 5 change state");
  for (const c of s.calibration_hours.cases) {
    const h = sky.hourQuality(c.dark, c.cloud, c.r_art, c.b_moon, c.aod550 === null ? 0 : sky.aerosolLossMag(c.aod550), c.natural);
    const e = c.expected;
    const tol = s.calibration_hours.tolerance;
    close(h.sqm, e.sqm, tol, `calibration hour sqm: ${c.name}`);
    close(h.nelm, e.nelm, tol, `calibration hour nelm: ${c.name}`);
    close(h.rArt, e.r_art, tol, `calibration hour r_art: ${c.name}`);
    close(h.bMoon, e.b_moon, tol, `calibration hour b_moon: ${c.name}`);
    close(h.rEq, e.r_eq, tol, `calibration hour r_eq: ${c.name}`);
    eq(h.usable, e.usable, `calibration hour usable: ${c.name}`);
    eq(sky.instantState(h), e.state, `calibration hour state: ${c.name}`);
  }
  {
    // The identities of the calibrated hour: the offset once, the chart offset on the reported scale only, r_eq with haze
    // from the limiting magnitude without the chart offset, and why() measuring its losses without the offset.
    const g = sky.sqmBrightnessFactor();
    const h = sky.hourQuality(true, 0.1, 0.9, 0.3);
    close(h.rArt, g * 1.9 - 1, 1e-12, "calibration r_art identity");
    close(h.bMoon, g * 0.3, 1e-12, "calibration b_moon identity");
    close(h.rEq, g * 2.2 - 1, 1e-12, "calibration r_eq identity");
    const sqm = 22 - 2.5 * Math.log10(2.2) - sky.SQM_OFFSET_MAG;
    close(h.sqm, sqm, 1e-12, "calibration sqm identity");
    close(h.nelm, zone.nelmFromSqm(sqm) + sky.CHART_OFFSET_MAG, 1e-12, "calibration reported nelm identity");
    for (const loss of [0.05, 0.4, 1]) {
      const hz = sky.hourQuality(true, 0.1, 0.9, 0.3, loss);
      close(hz.rEq, zone.ratioFromSqm(sky.sqmFromNelm(hz.nelm - sky.CHART_OFFSET_MAG)), 1e-9, `calibration r_eq with haze ${loss} excludes the chart offset`);
    }
    for (const n of [1, 1.2]) {
      const w = sky.why(0.1, 3, 20, 0, undefined, n);
      const nelm = (ratio: number): number => zone.nelmFromSqm(22 - 2.5 * Math.log10(n + Math.max(ratio, 0)));
      close(w.lightLoss, nelm(0) - nelm(3), 1e-12, `why light loss carries no offset (natural ${n})`);
      close(w.moonLoss, nelm(3) - nelm(20), 1e-12, `why moon loss carries no offset (natural ${n})`);
    }
  }

  const av: J = JSON.parse(readSource("test/fixtures/astr_aurora.vectors.json"));
  const auroraConstants: Record<string, number> = {
    g10: aurora.DIPOLE_G10,
    g11: aurora.DIPOLE_G11,
    h11: aurora.DIPOLE_H11,
    b0: aurora.DIPOLE_B0,
    pole_lat_deg: aurora.DIPOLE_POLE_LAT_DEG,
    pole_lon_deg: aurora.DIPOLE_POLE_LON_DEG,
    eligible_min_deg: aurora.ELIGIBLE_MIN_DEG,
  };
  for (const c of av.constants.cases) {
    close(auroraConstants[c.name], c.value, av.constants.tolerance, `aurora constant: ${c.name}`);
  }
  for (const c of av.dipole_latitude.cases) {
    close(aurora.dipoleLatitudeDeg(c.lat, c.lon), c.phi, av.dipole_latitude.tolerance, `aurora dipole latitude: ${c.name}`);
  }
  for (const c of av.eligibility.cases) {
    eq(aurora.eligible(c.lat, c.lon), c.eligible, `aurora eligibility: ${c.name}`);
  }
  for (const c of av.latitude_level.cases) {
    eq(aurora.eligibleDipoleLatitude(c.phi), c.eligible, `aurora latitude-level eligibility: ${c.phi}`);
  }
  for (const c of av.k_need.cases) {
    const what = `aurora Kp threshold: ${c.noaa_level ?? c.phi}`;
    const actual = aurora.kNeed(vectorNumber(c.phi));
    if (actual == null || c.expected == null) {
      eq(actual, c.expected, what);
    } else {
      close(actual, c.expected, av.k_need.tolerance, what);
    }
  }
  for (const c of av.chance_level.cases) {
    eq(
      aurora.chanceLevel(vectorNumber(c.kp), vectorNumber(c.phi)),
      c.expected,
      `aurora chance: Kp ${c.kp}, latitude ${c.phi}`,
    );
  }
  for (const c of av.blocker.cases) {
    eq(aurora.blocker(auroraViewing(c)), c.expected, `aurora viewing note: ${c.name}`);
  }
  for (const c of av.assessment.cases) {
    const latitude = vectorNumber(c.lat);
    const longitude = vectorNumber(c.lon);
    if ("eligible" in c) {
      eq(aurora.eligible(latitude, longitude), c.eligible, `aurora eligibility: ${c.name}`);
    }
    const assessment = aurora.assess(vectorNumber(c.kp), latitude, longitude, auroraViewing(c));
    if (assessment == null || c.expected == null) {
      eq(assessment, c.expected, `aurora assessment: ${c.name}`);
    } else {
      eq(assessment.level, c.expected.level, `aurora assessment level: ${c.name}`);
      eq(assessment.blocker, c.expected.blocker, `aurora assessment note: ${c.name}`);
      close(assessment.kNeed, c.expected.k_need, av.assessment.tolerance, `aurora assessment threshold: ${c.name}`);
      close(
        assessment.dipoleLatitude, c.expected.dipole_latitude,
        av.assessment.tolerance, `aurora assessment latitude: ${c.name}`,
      );
    }
  }
  for (const c of av.kp_bin.cases) {
    const epoch = Date.parse(c.instant) / 1000;
    eq(epoch, c.epoch, `aurora epoch: ${c.name}`);
    eq(aurora.kpBinStartEpoch(epoch), c.expected, `aurora UTC bin: ${c.name}`);
  }
  for (const c of av.kp_display.cases) {
    eq(aurora.kpDisplay(c.kp), c.expected, `aurora displayed Kp: ${c.kp}`);
  }
  checked = true;
}
