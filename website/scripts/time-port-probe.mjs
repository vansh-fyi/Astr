// Evaluates the TypeScript port in src/lib/time.ts at every sample point of content/data/time-fit.json and prints
// one JSON object: the largest absolute difference for each series, and the error of each shipped bezier measured
// again from the port. check-docs.mjs (timePortChecks) runs this and asserts the numbers.
// Node loads the port directly by stripping its types.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import {
  bezierError,
  bezierY,
  durationMs,
  durationRaw,
  framesAt,
  half,
  ladderNeighbourFactor,
  laplaceResidual,
  literalCurveDeviation,
  orbitProfile,
  oscillatorStep,
  sineProfile,
} from "../src/lib/time.ts";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const data = JSON.parse(readFileSync(join(ROOT, "content/data/time-fit.json"), "utf8"));
const e = data.eccentricity;
const kinds = { in: "in", out: "out", inOut: "in-out" };

const diff = (a, b) => Math.abs(a - b);
const maxOf = (list) => list.reduce((m, v) => Math.max(m, v), 0);
const out = { precision: data.precision, maxDiff: {}, fitErrors: {}, pointCount: data.port.points.length };

out.maxDiff.ladderMs = maxOf(data.ladder.steps.map((s) => diff(durationMs(s.f), s.ms)));
out.maxDiff.ladderRaw = maxOf(data.ladder.steps.map((s) => diff(durationRaw(s.f), s.raw)));
out.maxDiff.ladderFrames = maxOf(
  data.ladder.steps.flatMap((s) => [diff(framesAt(s.ms, 60), s.frames60), diff(framesAt(s.ms, 120), s.frames120)]),
);

for (const [key, kind] of Object.entries(kinds)) {
  const sample = data.port.samples[key];
  const token = data.fit.kinds[key].kepler.points;
  out.maxDiff[`${key}Kepler`] = maxOf(data.port.points.map((u, i) => diff(orbitProfile(kind, u, e), sample.kepler[i])));
  out.maxDiff[`${key}Sine`] = maxOf(data.port.points.map((u, i) => diff(sineProfile(kind, u), sample.sine[i])));
  out.maxDiff[`${key}Token`] = maxOf(data.port.points.map((u, i) => diff(bezierY(token, u), sample.token[i])));
  const errKepler = bezierError(token, (u) => orbitProfile(kind, u, e), 2001);
  out.fitErrors[key] = {
    max: errKepler.max,
    rms: errKepler.rms,
    threshold: data.fit.kinds[key].kepler.threshold,
    recordedMax: data.fit.kinds[key].kepler.roundedError.max,
  };
  const sine = data.fit.kinds[key].sine;
  const errSine = bezierError(sine.points, (u) => sineProfile(kind, u), 2001);
  out.fitErrors[`${key}Sine`] = { max: errSine.max, rms: errSine.rms, threshold: sine.threshold, recordedMax: sine.roundedError.max };
}

const osc = data.port.oscillator;
out.maxDiff.oscillatorBouncy = maxOf(osc.timesMs.map((t, i) => diff(oscillatorStep(t, data.spring.t0Ms, data.spring.bouncy.zeta), osc.bouncy[i])));
out.maxDiff.oscillatorSoft = maxOf(osc.timesMs.map((t, i) => diff(oscillatorStep(t, data.spring.t0Ms, data.spring.soft.zeta), osc.soft[i])));

const sc = data.port.scalars;
const steps = data.port.literalPathSteps;
const periods = [data.resonance.periodsDays.io, data.resonance.periodsDays.europa, data.resonance.periodsDays.ganymede];
out.maxDiff.scalars = maxOf([
  diff(literalCurveDeviation(e, "half", steps), sc.literalHalfOrbit),
  diff(literalCurveDeviation(e, "full", steps), sc.literalFullOrbit),
  diff(laplaceResidual(periods), sc.laplaceResidual),
  diff(ladderNeighbourFactor(data.ladder.ratioPerStep), sc.ladderNeighbourFactor),
  diff(half(0.5, e), sc.keplerHalfAtQuarter),
]);

console.log(JSON.stringify(out));
