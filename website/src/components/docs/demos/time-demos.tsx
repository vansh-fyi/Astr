import fit from "../../../../content/data/time-fit.json";
import { durationMs, durationRaw, framesAt } from "@/lib/time";

/** How each step is used. These are guidance (a proposal); the numbers come from the data. */
const STEP_CLASS: Record<number, string> = {
  13: "Feedback: a response to touch",
  21: "Feedback: a response to touch",
  34: "Transition: a surface changing while the user waits",
  55: "Transition: never above this step",
  89: "Ambient and brand: nobody is waiting",
  144: "Ambient and brand: nobody is waiting",
};

/** The duration ladder: every step, the raw f^(3/2), the rounded token and the frames it lasts. */
export function DurationTable() {
  return (
    <div className="docs-table-wrap">
      <table className="docs-table">
        <caption>
          T(f) = 1 ms times f^1.5, rounded to the nearest whole millisecond. The ratio between consecutive interface steps
          stays within {fit.ladder.maxRatioDeviationPercent.toFixed(2)} percent of phi^1.5 = {fit.ladder.ratioPerStep.toFixed(4)}{" "}
          (a proposal). Steps under 1.4 frames at 60 Hz read as a cut, so they are shown for the derivation only.
        </caption>
        <thead>
          <tr>
            <th>Step</th>
            <th>Token</th>
            <th>f^1.5</th>
            <th>ms</th>
            <th>Frames at 60 Hz</th>
            <th>Frames at 120 Hz</th>
            <th>Used for</th>
          </tr>
        </thead>
        <tbody>
          {fit.ladder.steps.map((s) => (
            <tr key={s.f}>
              <td>f{s.f}</td>
              <td>
                <code>--time-f{s.f}</code>
              </td>
              <td>{durationRaw(s.f).toFixed(3)}</td>
              <td>{durationMs(s.f)}</td>
              <td>{framesAt(durationMs(s.f), 60).toFixed(2)}</td>
              <td>{framesAt(durationMs(s.f), 120).toFixed(2)}</td>
              <td>{s.interface ? (STEP_CLASS[s.f] ?? "Interface") : "Derivation only"}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

const CURVES = [
  { key: "in", token: "--ease-orbit-in", label: "Leaving: a quarter orbit in" },
  { key: "out", token: "--ease-orbit-out", label: "Arriving: a quarter orbit out" },
  { key: "inOut", token: "--ease-orbit-in-out", label: "Between two resting states: a half orbit" },
] as const;

/** The fitted curves, with the error of the rounded curve against its Kepler profile and its span. */
export function EaseTable() {
  const span = fit.fit.kinds.in.kepler.roundedError.span;
  return (
    <div className="docs-table-wrap">
      <table className="docs-table">
        <caption>
          Errors are measured over {span}. The fit is least squares by the quoted script; control numbers are rounded to three
          decimals; the threshold is the maximum rounded error times (1 + {fit.fit.margin}), a margin of {Math.round(fit.fit.margin * 100)} percent
          that absorbs floating-point differences between machines and is not a quality target.
        </caption>
        <thead>
          <tr>
            <th>Token</th>
            <th>Use</th>
            <th>Control points</th>
            <th>RMS error</th>
            <th>Maximum error</th>
            <th>Threshold</th>
            <th>Sine fit maximum</th>
            <th>Shift from sine fit</th>
          </tr>
        </thead>
        <tbody>
          {CURVES.map((c) => {
            const k = fit.fit.kinds[c.key];
            return (
              <tr key={c.key}>
                <td>
                  <code>{c.token}</code>
                </td>
                <td>{c.label}</td>
                <td>
                  <code>cubic-bezier({k.kepler.points.join(", ")})</code>
                </td>
                <td>{k.kepler.roundedError.rms.toFixed(6)}</td>
                <td>{k.kepler.roundedError.max.toFixed(6)}</td>
                <td>{k.kepler.threshold.toFixed(6)}</td>
                <td>{k.sine.roundedError.max.toFixed(6)}</td>
                <td>{k.controlPointShift.toFixed(3)}</td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}
