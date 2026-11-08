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
      <table className="docs-table docs-time-table">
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
              <td>{s.interface ? (STEP_CLASS[s.f] ?? "Interface") : "Derivation only"}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

const CURVES = [
  { key: "in", token: "--ease-orbit-in", label: "Leaving" },
  { key: "out", token: "--ease-orbit-out", label: "Arriving" },
  { key: "inOut", token: "--ease-orbit-in-out", label: "Between resting states" },
] as const;

/** The fitted curves, one column each, with the error of the rounded curve against its Kepler profile. */
export function EaseTable() {
  const span = fit.fit.kinds.in.kepler.roundedError.span;
  const row = (label: string, cell: (key: (typeof CURVES)[number]["key"]) => string) => (
    <tr>
      <th scope="row">{label}</th>
      {CURVES.map((c) => (
        <td key={c.key}>{cell(c.key)}</td>
      ))}
    </tr>
  );
  return (
    <div className="docs-table-wrap">
      <table className="docs-table docs-time-table docs-time-ease">
        <caption>
          The points are the four numbers of cubic-bezier(x1, y1, x2, y2). Errors are measured as a {span}. The fit is least squares by the quoted script; control numbers are rounded to three
          decimals; the threshold is the maximum rounded error times (1 + {fit.fit.margin}), a margin of {Math.round(fit.fit.margin * 100)} percent
          that absorbs floating-point differences between machines and is not a quality target.
        </caption>
        <thead>
          <tr>
            <th>Quantity</th>
            {CURVES.map((c) => (
              <th key={c.key}>
                <code>{c.token}</code>
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          <tr>
            <th scope="row">Use</th>
            {CURVES.map((c) => (
              <td key={c.key}>{c.label}</td>
            ))}
          </tr>
          <tr>
            <th scope="row">Points</th>
            {CURVES.map((c) => (
              <td key={c.key}>
                <code>{fit.fit.kinds[c.key].kepler.points.join(", ")}</code>
              </td>
            ))}
          </tr>
          {row("RMS error", (k) => fit.fit.kinds[k].kepler.roundedError.rms.toFixed(6))}
          {row("Max error", (k) => fit.fit.kinds[k].kepler.roundedError.max.toFixed(6))}
          {row("Threshold", (k) => fit.fit.kinds[k].kepler.threshold.toFixed(6))}
          {row("Sine max", (k) => fit.fit.kinds[k].sine.roundedError.max.toFixed(6))}
          {row("Sine shift", (k) => fit.fit.kinds[k].controlPointShift.toFixed(3))}
        </tbody>
      </table>
    </div>
  );
}
