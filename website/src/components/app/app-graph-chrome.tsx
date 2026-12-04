import type { ReactNode, Ref, CSSProperties } from "react";
import { AppLegend, type LegendKind } from "./app-graphs";
import { F, stop, TONE_STOP, type Tone } from "./tokens";
import "./app-ui.css";

export function AppGraphHead({ title, legend }: { title: string; legend: ReactNode }) {
  return <div className="app-og-head"><span className="app-title">{title}</span>{legend}</div>;
}

export function AppGraphFrame({ children, wash, height = F.f144 + F.f89, grow = false, ref }: { children: ReactNode; wash?: Tone; height?: number; grow?: boolean; ref?: Ref<HTMLDivElement> }) {
  const size: CSSProperties = grow ? { minHeight: height, display: "grid", placeItems: "center" } : { height };
  return <div ref={ref} className="app-og-plot" style={{ ...size, ...(wash ? { backgroundImage: `linear-gradient(${stop(TONE_STOP[wash], 5)}, transparent)` } : {}) }}>{children}</div>;
}

export function AppGraphAxis({ labels }: { labels: string[] }) {
  return <div className="app-og-axis">{labels.map((label, index) => <span key={`${label}-${index}`}>{label}</span>)}</div>;
}

export function AppGraphTooltip({ title, value, tone = "deep-space", style }: { title: string; value: string; tone?: Tone; style?: CSSProperties }) {
  return <div className="app-og-tip" style={style}><strong>{title}</strong><span style={{ color: stop(TONE_STOP[tone]) }}>{value}</span></div>;
}

export function AppGraphChrome({ title = "Jupiter", wash = "deep-space", tooltip = true }: { title?: string; wash?: Tone; tooltip?: boolean }) {
  const items: { label: string; kind: LegendKind }[] = [{ label: "Object", kind: "object" }, { label: "Moon", kind: "moon" }];
  return <div className="app-ui app-graph-chrome"><AppGraphHead title={title} legend={<AppLegend items={items} objectTone={wash} />} /><AppGraphFrame wash={wash}><div className="app-screen-body"><span className="app-label-sm">Plot supplied by the caller</span>{tooltip && <AppGraphTooltip title="00:00" value="58° altitude" tone={wash} />}</div></AppGraphFrame><AppGraphAxis labels={["18:00", "00:00", "06:00"]} /></div>;
}
