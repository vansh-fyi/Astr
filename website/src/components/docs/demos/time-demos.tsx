import type { ReactNode } from "react";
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

/** An identifier as one code token: it never breaks inside, so a column keeps its token whole until the table stacks. */
const token = (text: string): ReactNode => (
  <code>
    <span className="docs-token">{text}</span>
  </code>
);

type HookColumn = { key: string; head: ReactNode; label: string };
type HookRow = { key: string; rowHead?: string; cells: ReactNode[] };

/**
 * A table with the shared hook of DocTable: `data-stack`, a `data-label` on every cell and the caption outside the
 * scrolling box. Below the narrow container the shell stacks each row as label and value pairs instead of scrolling
 * the table sideways; a row head (`rowHead`) becomes the heading of its block. DocTable takes plain strings only, and
 * these two tables hold a transposed layout and tokens that must stay whole, so they are written here.
 */
function HookTable({
  corner,
  columns,
  rows,
  caption,
}: {
  corner?: string;
  columns: HookColumn[];
  rows: HookRow[];
  caption: string;
}) {
  return (
    <figure className="docs-table-figure">
      <div className="docs-table-wrap">
        <table className="docs-table" data-stack role="table">
          <thead role="rowgroup">
            <tr role="row">
              {corner !== undefined && <th role="columnheader">{corner}</th>}
              {columns.map((c) => (
                <th key={c.key} role="columnheader">
                  {c.head}
                </th>
              ))}
            </tr>
          </thead>
          <tbody role="rowgroup">
            {rows.map((r) => (
              <tr key={r.key} role="row">
                {r.rowHead !== undefined && (
                  <th scope="row" role="rowheader">
                    {r.rowHead}
                  </th>
                )}
                {columns.map((c, i) => (
                  <td key={c.key} role="cell" data-label={c.label}>
                    <span className="docs-cell">{r.cells[i]}</span>
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <figcaption className="docs-table-caption">{caption}</figcaption>
    </figure>
  );
}

const LADDER_COLUMNS: HookColumn[] = ["Step", "Token", "f^1.5", "ms", "Frames at 60 Hz", "Used for"].map((label) => ({
  key: label,
  head: label,
  label,
}));

/** The duration ladder: every step, the raw f^(3/2), the rounded token and the frames it lasts. */
export function DurationTable() {
  return (
    <HookTable
      columns={LADDER_COLUMNS}
      rows={fit.ladder.steps.map((s) => ({
        key: `f${s.f}`,
        cells: [
          `f${s.f}`,
          token(`--time-f${s.f}`),
          durationRaw(s.f).toFixed(3),
          durationMs(s.f),
          framesAt(durationMs(s.f), 60).toFixed(2),
          s.interface ? (STEP_CLASS[s.f] ?? "Interface") : "Derivation only",
        ],
      }))}
      caption={`T(f) = 1 ms times f^1.5, rounded to the nearest whole millisecond. The ratio between consecutive interface steps stays within ${fit.ladder.maxRatioDeviationPercent.toFixed(2)} percent of phi^1.5 = ${fit.ladder.ratioPerStep.toFixed(4)} (a proposal). Steps under 1.4 frames at 60 Hz read as a cut, so they are shown for the derivation only.`}
    />
  );
}

const CURVES = [
  { key: "in", token: "--ease-orbit-in", label: "Leaving" },
  { key: "out", token: "--ease-orbit-out", label: "Arriving" },
  { key: "inOut", token: "--ease-orbit-in-out", label: "Between resting states" },
] as const;

type CurveKey = (typeof CURVES)[number]["key"];

/** The fitted curves, one column each, with the error of the rounded curve against its Kepler profile. */
export function EaseTable() {
  const span = fit.fit.kinds.in.kepler.roundedError.span;
  const rows: { label: string; cell: (key: CurveKey) => ReactNode }[] = [
    { label: "Use", cell: (k) => CURVES.find((c) => c.key === k)?.label },
    { label: "Points", cell: (k) => <code>{fit.fit.kinds[k].kepler.points.join(", ")}</code> },
    { label: "RMS error", cell: (k) => fit.fit.kinds[k].kepler.roundedError.rms.toFixed(6) },
    { label: "Max error", cell: (k) => fit.fit.kinds[k].kepler.roundedError.max.toFixed(6) },
    { label: "Threshold", cell: (k) => fit.fit.kinds[k].kepler.threshold.toFixed(6) },
    { label: "Sine max", cell: (k) => fit.fit.kinds[k].sine.roundedError.max.toFixed(6) },
    { label: "Sine shift", cell: (k) => fit.fit.kinds[k].controlPointShift.toFixed(3) },
  ];
  return (
    <HookTable
      corner="Quantity"
      columns={CURVES.map((c) => ({ key: c.key, head: token(c.token), label: c.token }))}
      rows={rows.map((r) => ({ key: r.label, rowHead: r.label, cells: CURVES.map((c) => r.cell(c.key)) }))}
      caption={`The points are the four numbers of cubic-bezier(x1, y1, x2, y2). Errors are measured as a ${span}. The fit is least squares by the quoted script; control numbers are rounded to three decimals; the threshold is the maximum rounded error times (1 + ${fit.fit.margin}), a margin of ${Math.round(fit.fit.margin * 100)} percent that absorbs floating-point differences between machines and is not a quality target.`}
    />
  );
}
