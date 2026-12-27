"use client";

import { useState, type CSSProperties } from "react";
import { AppHitTarget } from "./app-foundations";
import { Glyph, type GlyphName } from "./app-icons";
import { AppGraphAxis } from "./app-graph-chrome";
import { AppPassGraph } from "./app-object-graph";
import { F, stop, T } from "./tokens";
import "./app-ui.css";

/** One small glass tile in its 55 hit target. `tone` is deep space unless the caller says space grey; `filled` draws the solid glyph. */
function SkyTile({ glyph, label, onClick, pressed, grey = false, filled = false, round = false }: { glyph: GlyphName; label: string; onClick?: () => void; pressed?: boolean; grey?: boolean; filled?: boolean; round?: boolean }) {
  const tone = grey ? "var(--color-space-grey-300)" : "var(--color-deep-space-200)";
  return <AppHitTarget>
    <button type="button" className={`app-ui app-tile is-sm${round ? " is-round" : ""}`} style={{ ["--tone" as string]: tone } as CSSProperties} aria-label={label} aria-pressed={pressed} onClick={onClick}>
      <Glyph name={glyph} filled={filled} />
    </button>
  </AppHitTarget>;
}

/**
 * The header over the map (Flutter AstrSkyMapHeader): Back, the night picker, the title with the place or time line under it,
 * and the two layer tiles. A tile whose handler is missing is not drawn.
 */
export function AppSkyMapHeader({ title = "Sky Map", line, lineMaxLines = 1, onBack, onNight, nightFilled = false, onSatellites, satellitesOn = false, onConstellations, constellationsOn = false }: {
  title?: string; line?: string; lineMaxLines?: 1 | 2; onBack: () => void; onNight?: () => void; nightFilled?: boolean;
  onSatellites?: () => void; satellitesOn?: boolean; onConstellations?: () => void; constellationsOn?: boolean;
}) {
  return <div className="app-ui app-sky-header">
    <SkyTile glyph="chevron-left" label="Back to previous screen" onClick={onBack} />
    {onNight && <SkyTile glyph="calendar" filled={nightFilled} label="Choose a night" onClick={onNight} />}
    <div className="app-sky-header-copy">
      <span className="app-title">{title}</span>
      {line && <span className="app-label-sm" style={{ ["--sky-line-lines" as string]: lineMaxLines } as CSSProperties}>{line}</span>}
    </div>
    {onSatellites && <SkyTile glyph="satellite" label={satellitesOn ? "Hide satellites" : "Show satellites"} pressed={satellitesOn} onClick={onSatellites} />}
    {onConstellations && <SkyTile glyph="hierarchy" label="Show constellations" pressed={constellationsOn} onClick={onConstellations} />}
  </div>;
}

/**
 * The preview panel over the map (Flutter AstrSkyPathPanel): reload (back to live, the preview stays open), the title and the
 * selected moment, close, the Sky path graph, and the previous and next night either side of the date axis. While the path is
 * being worked out, or cannot be had, `message` replaces the title and there is no graph.
 */
export function AppSkyPathPanel({ title, moment, message, altitudes, index = 0, nowIndex, label, onChange, axis = [], onNow, onClose, onPreviousNight, onNextNight }: {
  title?: string; moment?: string; message?: string; altitudes?: number[]; index?: number; nowIndex?: number; label?: string;
  onChange?: (index: number) => void; axis?: string[]; onNow: () => void; onClose: () => void; onPreviousNight?: () => void; onNextNight?: () => void;
}) {
  const graph = altitudes !== undefined && altitudes.length > 1 && onChange !== undefined;
  return <div className="app-ui app-card app-sky-panel">
    <div className="app-sky-panel-head">
      <SkyTile glyph="refresh" label="Back to live" grey onClick={onNow} />
      <div className="app-sky-panel-copy">
        {graph && title ? <><span className="app-label-md">{title}</span>{moment && <span className="app-label-sm">{moment}</span>}</> : <span className="app-label-md">{message}</span>}
      </div>
      <SkyTile glyph="close" label="Close preview" grey onClick={onClose} />
    </div>
    {graph && <>
      <div className="app-og"><AppPassGraph wholeSky nowIndex={nowIndex} altitudes={altitudes} index={index} label={label ?? ""} onChange={onChange} /></div>
      <div className="app-sky-panel-foot">
        {onPreviousNight && <SkyTile glyph="chevron-left" label="Previous night" onClick={onPreviousNight} />}
        <div className="app-sky-panel-axis"><AppGraphAxis labels={axis} /></div>
        {onNextNight && <SkyTile glyph="chevron-right" label="Next night" onClick={onNextNight} />}
      </div>
    </>}
  </div>;
}

const COMPASS = ["N", "E", "S", "W"];

/**
 * The search action at the foot of the map (Flutter AstrSkyCompass): a round search tile inside a ring of compass marks that turns
 * with the phone. `heading` is the direction the map faces in degrees clockwise from north. The ring is decoration.
 */
export function AppSkyCompass({ heading = 0, following = false, onSearch }: { heading?: number; following?: boolean; onSearch: () => void }) {
  return <div className="app-ui app-sky-compass">
    <div className="app-sky-compass-ring" aria-hidden="true">
      {Array.from({ length: 8 }, (_, i) => {
        const angle = (i * 45 - heading) * Math.PI / 180;
        const style = { ["--dx" as string]: Math.sin(angle), ["--dy" as string]: -Math.cos(angle) } as CSSProperties;
        return i % 2 === 0 ? <span key={i} className="app-label-sm app-sky-compass-mark" style={style}>{COMPASS[i / 2]}</span> : <span key={i} className="app-sky-compass-dot" style={style} />;
      })}
    </div>
    <SkyTile glyph="search" label="Search sky map" round pressed={following} onClick={onSearch} />
  </div>;
}

/** Made-up samples, five minutes apart from noon to the next noon, as the object graph's Sky path uses. Nothing is computed. */
const PATH = [-48, -45, -38, -30, -21, -10, 1, 13, 25, 36, 47, 54, 58, 56, 50, 41, 30, 18, 6, -6, -18, -29, -38, -45, -48];

/** The panel with its slider live, for the page's previews and playground. `state` picks the panel's variant. */
export function AppSkyPathPanelExample({ state = "path", previous = true, next = true }: { state?: string; previous?: boolean; next?: boolean }) {
  const [index, setIndex] = useState(12);
  const [live, setLive] = useState(true);
  const hour = (i: number) => `${String((i + 12) % 24).padStart(2, "0")}:00`;
  const moment = `27 Dec \u00b7 ${hour(index)} \u00b7 ${Math.abs(PATH[index])}\u00b0 ${PATH[index] < 0 ? "below the horizon" : "NNE"}`;
  if (state === "calculating") return <AppSkyPathPanel message={"Calculating the path of Kochab\u2026"} onNow={() => undefined} onClose={() => undefined} />;
  if (state === "unavailable") return <AppSkyPathPanel message="Path unavailable for this night" onNow={() => undefined} onClose={() => undefined} />;
  return <AppSkyPathPanel title={"Kochab \u00b7 Preview"} moment={moment} altitudes={PATH} index={live ? 9 : index} nowIndex={9} label={moment}
    onChange={(i) => { setLive(false); setIndex(i); }} axis={["27 Dec", "Noon to noon", "28 Dec"]} onNow={() => { setLive(true); setIndex(9); }} onClose={() => undefined}
    onPreviousNight={previous ? () => undefined : undefined} onNextNight={next ? () => undefined : undefined} />;
}

/** The header with each tile's handler, for the previews. `state` is the situation the screen is in. */
export function AppSkyMapHeaderExample({ state = "live" }: { state?: string }) {
  const [satellites, setSatellites] = useState(false);
  const [art, setArt] = useState(true);
  const noop = () => undefined;
  if (state === "bare") return <AppSkyMapHeader onBack={noop} />;
  const line = state === "night" ? "27 Dec \u00b7 18:12\u201305:40" : state === "moment" ? "27 Dec \u00b7 23:50" : "Dehradun, India";
  return <AppSkyMapHeader line={line} lineMaxLines={state === "live" ? 1 : 2} onBack={noop} onNight={noop} nightFilled={state === "night"}
    onSatellites={() => setSatellites((v) => !v)} satellitesOn={satellites} onConstellations={() => setArt((v) => !v)} constellationsOn={art} />;
}

/** The compass with a heading that can be turned, for the previews. */
export function AppSkyCompassExample({ heading = 0, following = false }: { heading?: number; following?: boolean }) {
  return <AppSkyCompass heading={heading} following={following} onSearch={() => undefined} />;
}

/** Fixed made-up stars (x, y, radius, magnitude step). Nothing here is a real sky. */
const STARS: readonly [number, number, number, number][] = [
  [34, 40, 1, 3], [71, 112, 1, 4], [112, 28, 2, 1], [146, 77, 1, 5], [203, 44, 1, 3], [248, 96, 2, 2], [301, 38, 1, 4], [342, 83, 1, 3],
  [22, 171, 1, 5], [88, 203, 2, 2], [133, 161, 1, 4], [241, 168, 1, 3], [297, 151, 2, 1], [352, 192, 1, 5], [48, 262, 1, 3], [177, 255, 1, 4], [326, 243, 2, 2],
];
/** An illustrative pattern: lines between its stars, a faint wide stroke under a thin one, and its name in capitals. */
const PATTERN: readonly [number, number][] = [[48, 138], [82, 118], [116, 130], [144, 104], [176, 112], [166, 150], [130, 156], [116, 130]];
/** An illustrative path across the sky: above the horizon the line is solid, below it dashed, with an hour mark on each hour. */
const PATH_UP: readonly [number, number][] = [[212, 222], [240, 190], [276, 150], [316, 116], [352, 96]];
const PATH_DOWN: readonly [number, number][] = [[24, 250], [64, 262], [112, 262], [160, 244], [212, 222]];
const HOURS: readonly [number, number, string][] = [[64, 262, "20:00"], [160, 244, "22:00"], [240, 190, "00:00"], [316, 116, "02:00"]];
const pts = (list: readonly [number, number][]) => list.map(([x, y]) => `${x},${y}`).join(" ");

/**
 * The map's canvas, drawn by the app's painter, shown here as a static picture of its visual language (no Flutter widget draws it):
 * stars at the text role with opacity steps, a constellation pattern with its name, the horizon with its cardinal point, a sky
 * path (solid above the horizon, dashed below, an hour mark on each hour) with the selection ring, and satellites as a short
 * diagonal stroke for the major ones and a small square for the rest. Each layer can be left out.
 */
export function AppSkyMapCanvas({ pattern = true, path = true, satellites = true, horizon = true }: { pattern?: boolean; path?: boolean; satellites?: boolean; horizon?: boolean }) {
  const ink = stop("deep-space-50");
  const accent = stop("deep-space-200");
  return <div className="app-ui app-sky-canvas">
    <svg viewBox="0 0 377 289" role="img" aria-label="An illustration of the sky map's drawing language: stars, a constellation, the horizon, a sky path and satellites">
      {STARS.map(([x, y, r, mag]) => <circle key={`${x}-${y}`} cx={x} cy={y} r={r} fill={stop("space-grey-50", mag)} />)}
      {pattern && <g>
        <polyline points={pts(PATTERN)} fill="none" stroke={stop("deep-space-50", 3)} strokeWidth={F.f3} strokeLinecap="round" strokeLinejoin="round" />
        <polyline points={pts(PATTERN)} fill="none" stroke={stop("deep-space-50", 3)} strokeWidth={F.f1} strokeLinecap="round" strokeLinejoin="round" />
        <text x={108} y={176} fontSize={T.s2n} fontWeight={500} fill={stop("deep-space-50", 1)} textAnchor="middle" fontFamily="inherit">URSA MINOR</text>
      </g>}
      {horizon && <g>
        <path d="M0 270Q188 250 377 270" fill="none" stroke={stop("space-grey-50", 5)} strokeWidth={F.f1} />
        <text x={188} y={282} fontSize={T.s1n} fontWeight={500} fill={stop("space-grey-300")} textAnchor="middle" fontFamily="inherit">N</text>
      </g>}
      {path && <g>
        <polyline points={pts(PATH_DOWN)} fill="none" stroke={stop("deep-space-200", 2)} strokeWidth={F.f2} strokeDasharray={`${F.f5} ${F.f5}`} strokeLinecap="round" />
        <polyline points={pts(PATH_UP)} fill="none" stroke={accent} strokeWidth={F.f2} strokeLinecap="round" />
        {HOURS.map(([x, y, hour]) => <g key={hour}><circle cx={x} cy={y} r={F.f3} fill={ink} /><text x={x - F.f8} y={y - F.f8} fontSize={T.s1n} fontWeight={500} fill={ink} textAnchor="end" fontFamily="inherit">{hour}</text></g>)}
        <circle cx={212} cy={222} r={F.f13} fill="none" stroke={ink} strokeWidth={F.f2} />
      </g>}
      {satellites && <g stroke={ink} strokeWidth={F.f2} strokeLinecap="round" fill={ink}>
        <path d="M56 78l8 -8" fill="none" /><path d="M300 212l8 -8" fill="none" />
        <rect x={96} y={236} width={F.f3} height={F.f3} stroke="none" /><rect x={330} y={170} width={F.f3} height={F.f3} stroke="none" /><rect x={268} y={64} width={F.f3} height={F.f3} stroke="none" />
      </g>}
    </svg>
  </div>;
}
