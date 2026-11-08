"use client";

import { useEffect, useState, useSyncExternalStore } from "react";
import type { CSSProperties, ReactNode } from "react";
import fit from "../../../../content/data/time-fit.json";
import { EASE_ORBIT, F, SPRING, T, TIME, stop } from "@/components/app/tokens";
import {
  bezierError,
  bezierY,
  orbitProfile,
  oscillatorStep,
  overshoot,
  resonanceAngle,
  sineProfile,
} from "@/lib/time";
import type { BezierPoints, OrbitKind } from "@/lib/time";
import { DemoFrame } from "../documentation";
import { DemoControls, PlayPauseTile, PlayTile, ReplayTile } from "../demo-controls";

/* ---------------------------------------------------------------- shared */

const QUERY = "(prefers-reduced-motion: reduce)";

function subscribeMotion(onChange: () => void): () => void {
  const query = window.matchMedia(QUERY);
  query.addEventListener("change", onChange);
  return () => query.removeEventListener("change", onChange);
}

/** True when the reader asked for reduced motion. The server snapshot is true, so nothing moves before the page is live. */
function useReducedMotion(): boolean {
  return useSyncExternalStore(subscribeMotion, () => window.matchMedia(QUERY).matches, () => true);
}

/**
 * Play state of a demo. Motion starts by itself only when reduced motion is off; with reduced motion on, the demo is
 * drawn at rest and starts only when the reader presses Play.
 */
function usePlaying(): [boolean, () => void] {
  const reduced = useReducedMotion();
  const [wanted, setWanted] = useState<boolean | null>(null);
  const playing = wanted ?? !reduced;
  return [playing, () => setWanted(!playing)];
}

/** Flips a flag every period milliseconds while playing; a new run starts again from the first position. */
function useFlip(playing: boolean, period: number, run = 0): boolean {
  const [state, setState] = useState({ run, flag: false });
  useEffect(() => {
    if (!playing) return;
    const id = setInterval(() => setState((p) => ({ run, flag: p.run === run ? !p.flag : true })), period);
    return () => clearInterval(id);
  }, [playing, period, run]);
  return state.run === run ? state.flag : false;
}

/** A custom property set inline. */
const vars = (v: Record<string, string>): CSSProperties => v as CSSProperties;

const e = fit.eccentricity;
const KINDS = [
  { key: "in", kind: "in", label: "In", token: "--ease-orbit-in", css: "var(--ease-orbit-in)" },
  { key: "out", kind: "out", label: "Out", token: "--ease-orbit-out", css: "var(--ease-orbit-out)" },
  { key: "inOut", kind: "in-out", label: "In-out", token: "--ease-orbit-in-out", css: "var(--ease-orbit-in-out)" },
] as const satisfies readonly { key: string; kind: OrbitKind; label: string; token: string; css: string }[];
type KindKey = (typeof KINDS)[number]["key"];

/*
 * Plot geometry, from the Fibonacci tokens. The viewBox is as wide as the plot is drawn at its widest (the 377 container
 * cap: 55 + 144 + 144 + 34), so it renders at scale 1 and the labels (10), dots and strokes keep their token sizes.
 */
const W = F.f144 + F.f144;
const PAD = { l: F.f55, r: F.f34, t: F.f21, b: F.f34 };
const VBW = PAD.l + W + PAD.r;
const VBH = PAD.t + W + PAD.b;
const px = (x: number): number => PAD.l + x * W;
const py = (y: number): number => PAD.t + (1 - y) * W;
const path = (samples: readonly (readonly [number, number])[]): string =>
  samples.map(([x, y], i) => `${i === 0 ? "M" : "L"}${x.toFixed(2)} ${y.toFixed(2)}`).join(" ");
const DASHED = `${F.f8} ${F.f5}`;
const DOTTED = `${F.f1} ${F.f5}`;

type Line = { label: string; dash: string | undefined; width: number; colour: string };

function Legend({ lines }: { lines: readonly Line[] }) {
  return (
    <ul className="docs-time-legend">
      {lines.map((l) => (
        <li key={l.label}>
          <svg viewBox={`0 0 ${F.f55} ${F.f21}`} aria-hidden="true">
            <line
              x1={F.f3}
              x2={F.f55 - F.f3}
              y1={F.f21 / 2}
              y2={F.f21 / 2}
              stroke={l.colour}
              strokeWidth={l.width}
              strokeDasharray={l.dash}
              strokeLinecap="round"
            />
          </svg>
          <span>{l.label}</span>
        </li>
      ))}
    </ul>
  );
}

function Axes({ xLabel, yLabel, children }: { xLabel: string; yLabel: string; children: ReactNode }) {
  return (
    <svg className="docs-time-plot" viewBox={`0 0 ${VBW} ${VBH}`} role="img" aria-label={`${yLabel} against ${xLabel}`}>
      <rect x={px(0)} y={py(1)} width={W} height={W} fill="none" stroke={stop("space-grey-50", 5)} strokeWidth={F.f1} />
      <line x1={px(0)} x2={px(1)} y1={py(0.5)} y2={py(0.5)} stroke={stop("space-grey-50", 5)} strokeWidth={F.f1} />
      <line x1={px(0.5)} x2={px(0.5)} y1={py(0)} y2={py(1)} stroke={stop("space-grey-50", 5)} strokeWidth={F.f1} />
      {children}
      <text x={px(0.5)} y={VBH - F.f8} textAnchor="middle" fontSize={T.s2n}>
        {xLabel}
      </text>
      <text x={F.f8} y={PAD.t + W / 2} textAnchor="middle" fontSize={T.s2n} transform={`rotate(-90 ${F.f8} ${PAD.t + W / 2})`}>
        {yLabel}
      </text>
    </svg>
  );
}

/* --------------------------------------------------------- duration lanes */

const LANES = [13, 21, 34, 55, 89, 144] as const;

/** One dot per interface step, travelling that many spacing units in that step's duration, all on the in-out curve. */
export function DurationLanes() {
  const [playing, toggle] = usePlaying();
  const [run, setRun] = useState(0);
  const end = useFlip(playing, TIME.f144 + TIME.f89, run);
  return (
    <DemoFrame
      controls={
        <DemoControls label="Duration lanes">
          <PlayPauseTile playing={playing} onToggle={toggle} />
          <ReplayTile onReplay={() => setRun((r) => r + 1)} />
        </DemoControls>
      }
      caption="Each dot travels its own step, f13 to f144 spacing units, in its own duration token, on the in-out orbit curve. They start together and the longest lasts 1728 ms; the pause between trips is f89."
    >
      <div className="docs-time-lanes" data-end={end}>
        {LANES.map((f) => (
          <div key={f} className="docs-time-lane">
            <span className="docs-time-lane-label">
              <strong>f{f}</strong> {TIME[`f${f}`]} ms
            </span>
            <span className="docs-time-track" style={vars({ "--docs-time-run": `var(--spacing-f${f})`, "--docs-time-dur": `var(--time-f${f})` })}>
              <span className="docs-time-stop" />
              <span className="docs-time-dot" />
            </span>
          </div>
        ))}
      </div>
    </DemoFrame>
  );
}

/* ----------------------------------------------------------- easing plot */

const PLOT_POINTS = 120;
const samples = (f: (u: number) => number): [number, number][] =>
  Array.from({ length: PLOT_POINTS + 1 }, (_, i) => {
    const u = i / PLOT_POINTS;
    return [px(u), py(f(u))] as [number, number];
  });

/** The Kepler profile, its sine reference and the fitted cubic-bezier token, with a live maximum error. */
export function EasingPlot() {
  const [key, setKey] = useState<KindKey>("inOut");
  const [playing, toggle] = usePlaying();
  const end = useFlip(playing, TIME.f89 + TIME.f55);
  const sel = KINDS.find((k) => k.key === key) ?? KINDS[2];
  const points: BezierPoints = EASE_ORBIT[key];
  const kepler = (u: number): number => orbitProfile(sel.kind, u, e);
  const error = bezierError(points, (u) => orbitProfile(sel.kind, u, e), 2001);
  const lines: Line[] = [
    { label: "Kepler profile, e = 0.0167 (solid)", dash: undefined, width: F.f3, colour: stop("deep-space-200") },
    { label: "Sine, circular orbit (dashed)", dash: DASHED, width: F.f2, colour: stop("space-grey-300") },
    { label: "Fitted cubic-bezier token (dotted)", dash: DOTTED, width: F.f3, colour: stop("space-grey-50") },
  ];
  return (
    <DemoFrame
      controls={
        <DemoControls
          label="Curve"
          options={KINDS.map((k) => (
            <button
              key={k.key}
              type="button"
              className="app-ui app-button is-glass is-sm"
              aria-pressed={k.key === key}
              onClick={() => setKey(k.key)}
            >
              {k.label}
            </button>
          ))}
        >
          <PlayPauseTile playing={playing} onToggle={toggle} />
        </DemoControls>
      }
      caption={`Maximum error of ${sel.token} against the Kepler profile, computed here by the port: ${error.max.toFixed(6)}, a fraction of the 0 to 1 range, over x in [0, 1], 2001 points. The sine curve differs from the Kepler profile by at most ${fit.kepler.skew[key].maxAbsSkew.toFixed(4)} (same span).`}
    >
      <div className="docs-time-figure">
        <Axes xLabel="Time, as a fraction of the duration" yLabel="Progress">
          <path d={path(samples((u) => sineProfile(sel.kind, u)))} fill="none" stroke={stop("space-grey-300")} strokeWidth={F.f2} strokeDasharray={DASHED} />
          <path d={path(samples(kepler))} fill="none" stroke={stop("deep-space-200")} strokeWidth={F.f3} />
          <path
            d={path(samples((u) => bezierY(points, u)))}
            fill="none"
            stroke={stop("space-grey-50")}
            strokeWidth={F.f3}
            strokeDasharray={DOTTED}
            strokeLinecap="round"
          />
          <text x={px(0)} y={py(0) + F.f13} textAnchor="middle" fontSize={T.s2n}>0</text>
          <text x={px(1)} y={py(0) + F.f13} textAnchor="middle" fontSize={T.s2n}>1</text>
          <text x={px(0) - F.f5} y={py(1) + F.f5} textAnchor="end" fontSize={T.s2n}>1</text>
          <text x={px(0) - F.f5} y={py(0)} textAnchor="end" fontSize={T.s2n}>0</text>
        </Axes>
        <Legend lines={lines} />
        <div className="docs-time-race" style={vars({ "--docs-time-ease": sel.css })}>
          <span className="docs-time-race-label">
            <code>{sel.token}</code> over f89, 840 ms
          </span>
          <span className="docs-time-race-track" data-end={end}>
            <span className="docs-time-ball" />
          </span>
        </div>
      </div>
    </DemoFrame>
  );
}

/* ------------------------------------------------------------- skew plot */

const SKEW = [
  { key: "in", kind: "in", label: "In", dash: undefined, width: F.f3 },
  { key: "out", kind: "out", label: "Out", dash: DASHED, width: F.f2 },
  { key: "inOut", kind: "in-out", label: "In-out", dash: DOTTED, width: F.f3 },
] as const satisfies readonly { key: KindKey; kind: OrbitKind; label: string; dash: string | undefined; width: number }[];

/** Kepler profile minus sine reference, magnified: the skew the eccentricity adds. */
export function SkewPlot() {
  const top = Math.max(...SKEW.map((s) => fit.kepler.skew[s.key].maxAbsSkew)) * 1.25;
  const sy = (d: number): number => py(0.5 + d / (2 * top));
  const series = SKEW.map((s) => ({
    ...s,
    d: samples((u) => 0.5 + (orbitProfile(s.kind, u, e) - sineProfile(s.kind, u)) / (2 * top)),
  }));
  const lines: Line[] = SKEW.map((s) => ({
    label: `${s.label}: maximum ${fit.kepler.skew[s.key].maxAbsSkew.toFixed(4)} at u = ${fit.kepler.skew[s.key].at.toFixed(3)}`,
    dash: s.dash,
    width: s.width,
    colour: stop("space-grey-50"),
  }));
  return (
    <DemoFrame
      caption={`The skew is the Kepler profile minus the sine curve, as a fraction of the 0 to 1 range, over u in [0, 1], 2001 points. The vertical axis is magnified: its edges are plus and minus ${top.toFixed(4)}.`}
    >
      <div className="docs-time-figure">
        <Axes xLabel="u, as a fraction of the duration" yLabel="Kepler minus sine">
          {series.map((s) => (
            <path
              key={s.key}
              d={path(s.d)}
              fill="none"
              stroke={stop("space-grey-50")}
              strokeWidth={s.width}
              strokeDasharray={s.dash}
              strokeLinecap="round"
            />
          ))}
          <text x={px(0) - F.f5} y={sy(top) + F.f5} textAnchor="end" fontSize={T.s2n}>+{top.toFixed(3)}</text>
          <text x={px(0) - F.f5} y={sy(0)} textAnchor="end" fontSize={T.s2n}>0</text>
          <text x={px(0) - F.f5} y={sy(-top)} textAnchor="end" fontSize={T.s2n}>-{top.toFixed(3)}</text>
        </Axes>
        <Legend lines={lines} />
      </div>
    </DemoFrame>
  );
}

/* ----------------------------------------------------------- spring plot */

const SPRING_POINTS = 160;

/** Step response of the damped oscillator for both damping ratios, with the sampling horizon and the snapped end marked. */
export function SpringPlot() {
  const [tapped, setTapped] = useState(false);
  const horizon = SPRING.horizon;
  const bouncy = fit.spring.bouncy;
  const top = Math.ceil((1 + overshoot(bouncy.zeta)) * 10) / 10;
  const sx = (t: number): number => px(t / horizon);
  const sy = (v: number): number => py(v / top);
  const curve = (zeta: number): string =>
    path(Array.from({ length: SPRING_POINTS + 1 }, (_, i) => {
      const t = (i / SPRING_POINTS) * horizon;
      return [sx(t), sy(oscillatorStep(t, SPRING.t0, zeta))] as [number, number];
    }));
  const lines: Line[] = [
    { label: `Bouncy, zeta = phi^-2 = 0.382: overshoot ${(overshoot(bouncy.zeta) * 100).toFixed(1)} percent`, dash: undefined, width: F.f3, colour: stop("deep-space-200") },
    { label: `Soft, zeta = phi^-1 = 0.618: overshoot ${(overshoot(fit.spring.soft.zeta) * 100).toFixed(1)} percent`, dash: DASHED, width: F.f2, colour: stop("space-grey-300") },
    { label: "Target, 1.0 (dotted)", dash: DOTTED, width: F.f2, colour: stop("space-grey-50") },
  ];
  const before = bouncy.linear.valueBeforeSnap;
  return (
    <DemoFrame
      controls={
        <DemoControls label="Tap response">
          <PlayTile label="Play the tap" onPlay={() => setTapped((v) => !v)} />
        </DemoControls>
      }
      caption={`Natural period T0 = ${SPRING.t0} ms (f55). The list for linear() is sampled over the horizon of ${horizon} ms (f89) and stretched to the unit interval, so the token is valid only with a duration of ${horizon} ms. The last sample is snapped to 1: the bouncy response there is ${before}, an error of ${bouncy.linear.snappedEndError.toFixed(4)} of the 0 to 1 range, at the end of the horizon.`}
    >
      <div className="docs-time-figure">
        <Axes xLabel={`Time in ms, 0 to ${horizon}`} yLabel="Response">
          <line x1={px(0)} x2={px(1)} y1={sy(1)} y2={sy(1)} stroke={stop("space-grey-50")} strokeWidth={F.f2} strokeDasharray={DOTTED} strokeLinecap="round" />
          <path d={curve(fit.spring.soft.zeta)} fill="none" stroke={stop("space-grey-300")} strokeWidth={F.f2} strokeDasharray={DASHED} />
          <path d={curve(bouncy.zeta)} fill="none" stroke={stop("deep-space-200")} strokeWidth={F.f3} />
          <line x1={sx(SPRING.t0)} x2={sx(SPRING.t0)} y1={py(0)} y2={py(1)} stroke={stop("space-grey-50", 4)} strokeWidth={F.f1} />
          <text x={sx(SPRING.t0) + F.f3} y={py(0) - F.f5} fontSize={T.s2n}>T0</text>
          <text x={sx(bouncy.peakTimeMs) + F.f8} y={sy(1 + overshoot(bouncy.zeta)) + F.f3} fontSize={T.s2n}>
            +{(overshoot(bouncy.zeta) * 100).toFixed(1)} percent
          </text>
          <circle cx={sx(horizon)} cy={sy(before)} r={F.f5} fill="none" stroke={stop("space-grey-50")} strokeWidth={F.f2} />
          <circle cx={sx(horizon)} cy={sy(1)} r={F.f3} fill={stop("space-grey-50")} />
          <text x={px(1) - F.f8} y={sy(1) - F.f13} textAnchor="end" fontSize={T.s2n}>snapped end</text>
          <text x={px(0) - F.f5} y={py(1) + F.f5} textAnchor="end" fontSize={T.s2n}>{top.toFixed(1)}</text>
          <text x={px(0) - F.f5} y={sy(1) + F.f3} textAnchor="end" fontSize={T.s2n}>1</text>
          <text x={px(0) - F.f5} y={py(0)} textAnchor="end" fontSize={T.s2n}>0</text>
        </Axes>
        <Legend lines={lines} />
        <div className="docs-time-race" style={vars({ "--docs-time-ease": "var(--ease-spring)" })}>
          <span className="docs-time-race-label">
            <code>--ease-spring</code> over f89, 840 ms, on a tap
          </span>
          <span className="docs-time-race-track is-spring" data-end={tapped}>
            <span className="docs-time-ball" />
          </span>
        </div>
      </div>
    </DemoFrame>
  );
}

/* ------------------------------------------------------------- resonance */

type Base = "f144" | "f89";
type Mode = "laplace" | "ladder";
const BASES: readonly Base[] = ["f144", "f89"];
const NEIGHBOURS: Record<Base, readonly [number, number, number]> = {
  f144: [TIME.f55, TIME.f89, TIME.f144],
  f89: [TIME.f34, TIME.f55, TIME.f89],
};
const TRACKS = [F.f55, F.f89, F.f144] as const;
const DOTS = [F.f3, F.f5, F.f8] as const;
const PHASES = [180, 0, 0] as const;
/* The viewBox is as wide as the drawing renders (the 377 cap: 144 + 144 + 89), so dots (3, 5, 8) and strokes keep their token sizes. */
const RES = F.f144 * 2 + F.f89;

/** Three dots on three tracks, with the resonance angle read out live. */
export function ResonanceDemo() {
  const [base, setBase] = useState<Base>("f144");
  const [mode, setMode] = useState<Mode>("laplace");
  const [playing, toggle] = usePlaying();
  const [clock, setClock] = useState(0);
  const p = TIME[base];
  const periods: readonly [number, number, number] = mode === "laplace" ? [p, p * 2, p * 4] : NEIGHBOURS[base];
  useEffect(() => {
    if (!playing) return;
    let frame = 0;
    let last = performance.now();
    const tick = (now: number): void => {
      setClock((v) => v + (now - last));
      last = now;
      frame = requestAnimationFrame(tick);
    };
    frame = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(frame);
  }, [playing]);
  const angle = (((resonanceAngle(clock, periods, PHASES) % 360) + 360) % 360);
  const holds = Math.abs(angle - 180) < 0.05;
  const select = (next: () => void): void => {
    next();
    setClock(0);
  };
  return (
    <DemoFrame
      controls={
        <DemoControls
          label="Loop periods"
          options={
            <>
              {BASES.map((b) => (
                <button key={b} type="button" className="app-ui app-button is-glass is-sm" aria-pressed={b === base} onClick={() => select(() => setBase(b))}>
                  P = {b} ({TIME[b]} ms)
                </button>
              ))}
              <button type="button" className="app-ui app-button is-outline is-sm" aria-pressed={mode === "laplace"} onClick={() => select(() => setMode("laplace"))}>
                P, 2P, 4P
              </button>
              <button type="button" className="app-ui app-button is-outline is-sm" aria-pressed={mode === "ladder"} onClick={() => select(() => setMode("ladder"))}>
                Ladder neighbours
              </button>
            </>
          }
        >
          <PlayPauseTile playing={playing} onToggle={toggle} />
        </DemoControls>
      }
      caption={
        mode === "laplace"
          ? "Only P is a ladder step. 2P and 4P are exact multiples, written calc(var(--time-f144) * 2) and calc(var(--time-f144) * 4) (the same with f89). The angle stays at 180 degrees, so the three dots are never in line together."
          : "Three consecutive ladder steps are not in the ratio 1:2:4 (the factor is 0.0145), so the angle drifts and the guarantee against a triple conjunction is lost."
      }
    >
      <div className="docs-time-figure">
        <svg className="docs-time-plot" viewBox={`0 0 ${RES} ${RES}`} role="img" aria-label="Three dots on three concentric tracks">
          {TRACKS.map((r) => (
            <circle key={r} cx={RES / 2} cy={RES / 2} r={r} fill="none" stroke={stop("space-grey-50", 5)} strokeWidth={F.f1} />
          ))}
          {TRACKS.map((r, i) => {
            const theta = ((PHASES[i] + (360 * clock) / periods[i]) * Math.PI) / 180;
            return (
              <circle
                key={r}
                cx={RES / 2 + r * Math.cos(theta)}
                cy={RES / 2 - r * Math.sin(theta)}
                r={DOTS[i]}
                fill={i === 1 ? "none" : stop("space-grey-50")}
                stroke={stop("space-grey-50")}
                strokeWidth={F.f2}
              />
            );
          })}
        </svg>
        <ul className="docs-time-legend">
          {periods.map((period, i) => (
            <li key={i}>
              <svg viewBox={`0 0 ${F.f55} ${F.f21}`} aria-hidden="true">
                <circle cx={F.f55 / 2} cy={F.f21 / 2} r={DOTS[i]} fill={i === 1 ? "none" : stop("space-grey-50")} stroke={stop("space-grey-50")} strokeWidth={F.f2} />
              </svg>
              <span>
                {["Inner", "Middle", "Outer"][i]} track, period{" "}
                {mode === "laplace" ? ["P", "calc(P * 2)", "calc(P * 4)"][i] : `step ${["one", "two", "three"][i]} of three`}: {period} ms
              </span>
            </li>
          ))}
        </ul>
        <p className="docs-time-readout" data-holds={holds}>
          Resonance angle, phi1 - 3 phi2 + 2 phi3: <strong>{angle.toFixed(1)} degrees</strong>{" "}
          {holds ? "(holds at 180: no triple conjunction)" : "(drifts: the guarantee is lost)"}
        </p>
      </div>
    </DemoFrame>
  );
}
