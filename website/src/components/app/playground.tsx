"use client";

import { useEffect, useId, useState, type ComponentProps, type ReactNode } from "react";
import { CodeBlock } from "../docs/code-block";
import { COMPONENT_CONFIGS } from "./component-playgrounds";
import { AppButton, AppIconTile, Glyph, type GlyphName } from "./app-icons";
import { AppToggle } from "./app-toggle";
import { AppTextField } from "./app-text-field";
import { AppNavBar, type NavTab } from "./app-nav-bar";
import { TIME, TONE_LABEL, dartTone, type Tone } from "./tokens";
import { AppCloudCoverGraph, AppConditionsGraph, AppGraphEmpty, AppLegend } from "./app-graphs";
import { AppGraphFrame } from "./app-graph-chrome";
import { AppBusyAction } from "./app-feedback";
import { AppListRow, AppPill, AppSectionHeader } from "./app-foundations";
import { MOON_RISE_MINUTES } from "@/lib/viz-data";
import { AppObjectGraph, PassGraphExample, SkyPathExample, isPlotted, objectGraphNotes, objectGraphStatuses, type ObjectGraphState } from "./app-object-graph";
import { AppStage, AppCloudBar, type AppCloudAqi, AppConditionsCard, AppEventTimes, AppFrame, AppHeroRegion, AppHighlights, type AppHighlightItem, type AppHighlightsState, AppMoonCard, AppSkyHero, type AppHeroState, AppSkyState, AppVisibilityCard, type AppDataState, type AppTimeValue, type SkyStateKey, moonPhase } from "./app-widgets";

type Opt = { value: string; label?: string };
type Control =
  | { kind: "segment"; key: string; label: string; options: Opt[] }
  | { kind: "toggle"; key: string; label: string }
  | { kind: "range"; key: string; label: string; min: number; max: number; step?: number; unit?: string };
export type Values = Record<string, string | number | boolean>;

export interface Config {
  controls: Control[];
  showControl?: (key: string, values: Values) => boolean;
  initial: Values;
  preview: (v: Values) => ReactNode;
  react: (v: Values) => string;
  flutter: (v: Values) => string;
  column?: boolean;
}

const opts = (...values: string[]): Opt[] => values.map((value) => ({ value }));
const TONES: Opt[] = (Object.keys(TONE_LABEL) as Tone[]).map((value) => ({ value, label: TONE_LABEL[value] }));
const tone = (v: Values) => v.tone as Tone;
/** A saved place name too long for the top bar's pill, to show the ellipsis. */
const LONG_PLACE = "Rothera Research Station, Adelaide Island";
/** App artwork for each sky state, as SKY_STATE_ASSETS names it. */
const SKY_IMAGE: Record<string, string> = {
  milkyWayVisible: "milky_way", starrySkies: "starry_sky", planetsVisible: "planets",
  fewStars: "few_stars", cloudy: "cloudy", tooMuchLight: "excessive_light_pollution",
};

/** The conditions card's facts line: Reading the sky while a new selection loads, else the night's dark hours. The
 * facts are their own input, so a failed or unsupported day of events leaves them in place. */
const conditionsSubtitle = (v: Values): string =>
  v.times === "loading" ? "Reading the sky" : v.night === "polar" ? "No astronomical night" : v.night === "cloudy" ? "7 dark hours, moon up for 2" : "8 dark hours, moon down";

/**
 * One example day of events for each times state: the four cells and the note under them. The four cells are always
 * there. A cell with no time shows `--:--`: `{}` when it is unavailable, `{ spoken }` for a confirmed answer, which a
 * screen reader hears instead. The note says why in plain words, with today when the selected date is the place's own
 * today and on this date otherwise. Only a recoverable failure offers Retry beside the note: an unsupported date, a
 * height requirement, an indeterminate slot and a calculation failure that would fail again have none.
 */
type ConditionsTimes = { cells?: [AppTimeValue, AppTimeValue, AppTimeValue, AppTimeValue]; state?: "loading"; note?: string; retry?: boolean };
const conditionsTimes = (v: Values): ConditionsTimes => {
  const sun: [AppTimeValue, AppTimeValue] = v.night === "polar" ? [{ time: "03:40" }, { time: "22:18" }] : [{ time: "06:12" }, { time: "18:47" }];
  const when = v.date === "other" ? "on this date" : "today";
  const none: [AppTimeValue, AppTimeValue, AppTimeValue, AppTimeValue] = [{}, {}, {}, {}];
  switch (v.times) {
    case "partial": return { cells: [sun[0], {}, { time: "21:30" }, { time: "08:02" }], note: `Sunset unavailable ${when}` };
    case "two": return { cells: [sun[0], {}, { time: "21:30" }, {}], note: `Sunset and moonset unavailable ${when}` };
    case "absent": return { cells: [...sun, { time: "21:30" }, { spoken: `No set ${when}` }], note: `The Moon doesn't set ${when}` };
    case "whole-day": return {
      cells: [{ spoken: "Stays above the horizon" }, { spoken: "Stays above the horizon" }, { time: "21:30" }, { spoken: `No set ${when}` }],
      note: `The Sun stays up all day${v.date === "other" ? " on this date" : ""} · The Moon doesn't set ${when}`,
    };
    case "unsupported": return { cells: none, note: "Rise and set times not supported for this date" };
    case "height": return { cells: none, note: "Rise and set times need a verified observer height" };
    case "failed": return { cells: none, note: `Rise and set times unavailable ${when}`, retry: true };
    case "failed-final": return { cells: none, note: `Rise and set times unavailable ${when}` };
    case "loading": return { state: "loading" };
    default: return { cells: [...sun, { time: "21:30" }, { time: "08:02" }] };
  }
};
const CELL_KEYS = ["sunrise", "sunset", "moonrise", "moonset"] as const;
const reactTimeValue = (t: AppTimeValue): string =>
  t.time ? `{ time: "${t.time}" }` : t.spoken ? `{ spoken: "${t.spoken}" }` : "{}";
const dartTimeValue = (t: AppTimeValue): string =>
  t.time ? `AstrTimeValue.time('${t.time}')` : t.spoken ? `AstrTimeValue.none('${t.spoken}')` : "AstrTimeValue.none()";
const conditionsReact = (v: Values): string => {
  const t = conditionsTimes(v);
  const times = t.cells ? `\n  times={{\n${t.cells.map((c, i) => `    ${CELL_KEYS[i]}: ${reactTimeValue(c)},`).join("\n")}\n  }}` : "";
  const state = t.state ? `\n  timesState="${t.state}"` : "";
  const note = t.note ? `\n  timesNote="${t.note}"` : "";
  const retry = t.retry ? `\n  onTimesRetry={retry}\n  timesRetryBusy={retrying}` : "";
  const aqi = v.aqi ? `\n  aqi={{ state: "data", value: 42 }}` : "";
  return `<AppConditionsCard\n  title="Today"\n  subtitle="${conditionsSubtitle(v)}"\n  cloud={${v.cloud}}${aqi}${times}${note}${retry}${state}\n/>`;
};
const conditionsFlutter = (v: Values): string => {
  const t = conditionsTimes(v);
  const cells = t.cells ? t.cells.map((c, i) => `\n  ${CELL_KEYS[i]}: ${dartTimeValue(c)},`).join("") : "";
  const state = t.state ? `\n  timesState: AstrDataState.${t.state},` : "";
  // Dart quotes a string with an apostrophe in double quotes rather than escaping it.
  const note = t.note ? `\n  timesNote: ${t.note.includes("'") ? `"${t.note}"` : `'${t.note}'`},` : "";
  const retry = t.retry ? `\n  onTimesRetry: retry,\n  timesRetryBusy: retrying,` : "";
  const aqi = v.aqi ? `\n  aqi: AstrCloudAqi(state: AstrDataState.data, value: 42),` : "";
  return `AstrConditionsCard(\n  title: 'Today',\n  subtitle: '${conditionsSubtitle(v)}',\n  cloud: ${v.cloud},${aqi}${cells}${note}${retry}${state}\n)`;
};

/**
 * The example AQI foot for each choice (the cloud bar's `aqi`, `AstrCloudAqi`): off draws none. Data and stale show a
 * value; stale and the two failures carry the plain note. Only a recoverable failure (unavailable) offers Retry, and
 * only when the control asks for it: an unsupported date has none.
 */
type AqiExample = { state: AppDataState; value?: number; note?: string; retry: boolean };
const AQI_NOTES = { stale: "Air quality updated 09:00", unavailable: "Air quality unavailable", unsupported: "Air quality not supported for this date" };
const aqiExample = (v: Values): AqiExample | null => {
  const value = Math.round(Number(v.aqiValue));
  switch (v.aqi) {
    case "data": return { state: "data", value, retry: false };
    case "stale": return { state: "stale", value, note: AQI_NOTES.stale, retry: false };
    case "loading": return { state: "loading", retry: false };
    case "unavailable": return { state: "unavailable", note: AQI_NOTES.unavailable, retry: Boolean(v.aqiRetry) };
    case "unsupported": return { state: "unavailable", note: AQI_NOTES.unsupported, retry: false };
    default: return null;
  }
};
const aqiReact = (a: AqiExample): string =>
  `{{ state: "${a.state}"${a.value !== undefined ? `, value: ${a.value}` : ""}${a.note ? `, note: "${a.note}"` : ""}${a.retry ? ", onRetry: retryAqi, retryBusy: aqiRetrying" : ""} }}`;
const aqiDart = (a: AqiExample): string =>
  `AstrCloudAqi(state: AstrDataState.${a.state}${a.value !== undefined ? `, value: ${a.value}` : ""}${a.note ? `, note: '${a.note}'` : ""}${a.retry ? ", onRetry: retryAqi, retryBusy: aqiRetrying" : ""})`;

/**
 * A pressed example Retry: true for TIME.f144 (a stand-in for the calculation, not a motion step), while the component
 * draws its Loading variant, then false, so the example returns to its recoverable failure and can be pressed again.
 */
function useExampleRetry(): [boolean, (on: boolean) => void] {
  const [retrying, setRetrying] = useState(false);
  useEffect(() => {
    if (!retrying) return;
    const reply = window.setTimeout(() => setRetrying(false), TIME.f144);
    return () => window.clearTimeout(reply);
  }, [retrying]);
  return [retrying, setRetrying];
}

/**
 * The sky hero preview. A recoverable limitation's Retry works: pressed, the hero is its Loading variant (the spinner
 * and Reading the sky) until the example reply, then the limitation returns (useExampleRetry).
 */
function SkyHeroPreview({ v }: { v: Values }) {
  const [retrying, setRetrying] = useExampleRetry();
  const hero = <AppSkyHero {...(heroProps(v) as Parameters<typeof AppSkyHero>[0])} onRetry={heroRetry(v) ? () => setRetrying(true) : undefined} retryBusy={retrying} />;
  return v.region ? <AppFrame height="f610"><AppHeroRegion>{hero}</AppHeroRegion></AppFrame> : hero;
}

/**
 * The conditions card preview. A recoverable failure's Retry works: pressed, the times are their Loading variant (the
 * spinner in every cell, no note, no Retry) until the example reply, then the failure returns (useExampleRetry).
 */
function ConditionsCardPreview({ v }: { v: Values }) {
  const t = conditionsTimes(v);
  const [retrying, setRetrying] = useExampleRetry();
  const shown = t;
  const times = shown.cells ? Object.fromEntries(shown.cells.map((c, i) => [CELL_KEYS[i], c])) : undefined;
  return (
    <AppConditionsCard
      title="Today"
      subtitle={conditionsSubtitle(v)}
      cloud={Number(v.cloud)}
      aqi={v.aqi ? { state: "data", value: 42 } : undefined}
      times={times}
      timesState={shown.state}
      timesNote={shown.note}
      onTimesRetry={shown.retry ? () => setRetrying(true) : undefined}
      timesRetryBusy={retrying}
    />
  );
}

/**
 * The object detail screen's rise and set for one example object (Sirius) on its typed day: the RISES and SETS cells
 * of the shared event times, and under them at most one info pill that says why a cell has no time, with Retry beside
 * it only for a recoverable failure. The words are the conditions card's, with the object's name for a confirmed
 * answer. A missing sky position is the catalogue's input, not a calculation. The fixtures are controlled inputs, not
 * a calculation; the app's widget tests drive the same states through the real provider and the JPL adapter.
 */
type ObjectTimes = { cells?: [AppTimeValue, AppTimeValue]; state?: "loading"; note?: string; retry?: boolean };
const objectTimes = (v: Values): ObjectTimes => {
  const none: [AppTimeValue, AppTimeValue] = [{}, {}];
  switch (v.times) {
    case "absent": return { cells: [{ time: "21:04" }, { spoken: "No set today" }], note: "Sirius doesn't set today" };
    case "indeterminate": return { cells: [{ time: "21:04" }, {}], note: "Set unavailable today" };
    case "whole-day": return { cells: [{ spoken: "Stays above the horizon" }, { spoken: "Stays above the horizon" }], note: "Sirius stays up all day" };
    case "unsupported": return { cells: none, note: "Rise and set times not supported for this date" };
    case "height": return { cells: none, note: "Rise and set times need a verified observer height" };
    case "failed": return { cells: none, note: "Rise and set times unavailable today", retry: true };
    case "failed-final": return { cells: none, note: "Rise and set times unavailable today" };
    case "no-position": return { cells: none, note: "Rise and set times need a sky position" };
    case "loading": return { state: "loading" };
    default: return { cells: [{ time: "21:04" }, { time: "09:31" }] };
  }
};
const OBJECT_LABELS = ["RISES", "SETS"] as const;
const objectTimesReact = (v: Values): string => {
  const t = objectTimes(v);
  const events = t.cells
    ? `\n  events={[\n${t.cells.map((c, i) => `    { label: "${OBJECT_LABELS[i]}", value: ${reactTimeValue(c)} },`).join("\n")}\n  ]}`
    : `\n  events={[{ label: "RISES" }, { label: "SETS" }]}`;
  const state = t.state ? `\n  state="${t.state}"` : "";
  const note = t.note ? `\n  note="${t.note}"` : "";
  const retry = t.retry ? `\n  onRetry={retry}\n  retryBusy={retrying}` : "";
  return `<AppEventTimes${events}${state}${note}${retry}\n/>\n<AppPill text="UTC+5:30" quiet />`;
};
const objectTimesFlutter = (v: Values): string => {
  const t = objectTimes(v);
  const cells = (t.cells ?? [undefined, undefined]).map((c, i) => `\n    AstrEventTime('${OBJECT_LABELS[i]}', ${c ? dartTimeValue(c) : "null"}),`).join("");
  const state = t.state ? `\n  state: AstrDataState.${t.state},` : "";
  // Dart quotes a string with an apostrophe in double quotes rather than escaping it.
  const note = t.note ? `\n  note: ${dartString(t.note)},` : "";
  const retry = t.retry ? `\n  onRetry: retry,\n  retryBusy: retrying,` : "";
  return `AstrEventTimes(\n  events: <AstrEventTime>[${cells}\n  ],${state}${note}${retry}\n),\nAstrPill('UTC+5:30', quiet: true),`;
};

/**
 * The object detail's rise and set above its graph, as the screen stacks them. A recoverable failure's Retry works:
 * pressed, the cells are their Loading variant (the spinner in both, no note, no Retry; the UTC offset pill stays)
 * until the example reply, then the failure returns (useExampleRetry).
 */
function ObjectGraphPreview({ v }: { v: Values }) {
  const [retrying, setRetrying] = useExampleRetry();
  const [retryingGraph, setRetryingGraph] = useExampleRetry();
  const t = objectTimes(v);
  return (
    <>
      <div className="app-object-times">
        <AppEventTimes
          events={OBJECT_LABELS.map((label, i) => ({ label, value: t.cells?.[i] }))}
          state={t.state ?? "data"}
          note={t.note}
          onRetry={t.retry ? () => setRetrying(true) : undefined}
          retryBusy={retrying}
        />
        <AppPill text="UTC+5:30" quiet />
      </div>
      <AppObjectGraph variant={v.variant as "visibility" | "altitude"} objectId={String(v.object)} tone={tone(v)} horizon={Boolean(v.horizon)}
        state={retryingGraph ? (v.graph === "moon-failed" ? "moon-loading" : "loading") : v.graph as ObjectGraphState}
        onRetry={v.graph === "failed" || v.graph === "moon-failed" ? () => setRetryingGraph(true) : undefined} />
    </>
  );
}

function objectGraphFlutter(v: Values): string {
  if (v.variant === "altitude") return "// Altitude-only view is proposed; the app uses VisibilityGraphWidget.\nVisibilityGraphWidget(objectId: 'jupiter')";
  const graph = v.graph as ObjectGraphState;
  const status = isPlotted(graph) ? undefined : objectGraphStatuses[graph];
  const note = isPlotted(graph) ? objectGraphNotes[graph] : undefined;
  const pill = note ? `// Pill under the axis: ${note.text}${note.retry ? ", with the small replay Retry beside it" : ""}.\n` : "";
  const fixture = status
    ? `// Graph result: ${status.title}${graph === "failed" ? " (recoverable; Retry switches to Loading)" : ""}.\n`
    : graph === "curve-only" ? "// Object curve available; optional layers pending or unavailable.\n"
    : graph === "single-marker" ? "// Object curve and one certified moonrise; Moon curve failed, not recoverable.\n"
    : graph === "moon-failed" ? "// Object curve, cloud and moonrise; Moon curve failed, recoverable.\n"
    : graph === "no-marker" ? "// Certified curves and cloud forecast; the second date's moonrise indeterminate.\n" : "";
  return `${fixture}${pill}VisibilityGraphWidget(\n  objectId: '${v.object}',\n${v.tone !== "deep-space" ? `  tone: AstrTone.${dartTone(v.tone as Tone)},\n` : ""})${v.horizon ? "\n// Horizon view: proposed, not in the app yet." : ""}`;
}

/**
 * The Atmospherics sheet's graph region for one example night: the legend, the plot frame and at most one info pill
 * under it. The frame always holds a plot: the graph on a night, or the empty plot (grid and `--:--` time slots, with
 * the spinner while loading) when the night is missing. Why something is missing is said only in the pill, in short
 * words with the full meaning spoken, joined with a middle dot when several things are missing. Only a recoverable
 * failure offers Retry, beside the pill. The fixtures are controlled inputs on the example night, not a calculation.
 */
type NotePart = { text: string; spoken?: string; hidden?: boolean; retry?: boolean };
const NIGHT_NOTE: Record<string, NotePart> = {
  loading: { text: "Loading…", hidden: true },
  polar: { text: "No night on this date", spoken: "No night on this date. The Sun does not set here on this date, so there is no night" },
  unsupported: { text: "Not supported", spoken: "Night not supported for this date" },
  height: { text: "Needs verified height", spoken: "The night needs a verified observer height" },
  failed: { text: "Not available", spoken: "Night not available", retry: true },
  "failed-final": { text: "Not available", spoken: "Night not available" },
};
const CURVE_NOTE: Record<string, NotePart> = {
  unsupported: { text: "Moon altitude not supported for this date" },
  failed: { text: "Moon altitude unavailable", retry: true },
};
const RISE_NOTE: NotePart = { text: "Moonrise unavailable after midnight" };
const GRAPH_LEGEND = [{ label: "CLOUD COVER", kind: "cloud" }, { label: "MOON", kind: "moon" }, { label: "PRIME VIEW", kind: "prime" }, { label: "NOW", kind: "now" }] as const;
/** The one note under the graph: the night's part alone when there is no plot, else the curve's and the late rise's. */
const graphNote = (v: Values, curve: string): { text: string; spoken?: string; hidden: boolean; retry: boolean } | undefined => {
  const night = NIGHT_NOTE[String(v.state)];
  const parts: NotePart[] = night ? [night] : [CURVE_NOTE[curve], v.rise === "late" ? RISE_NOTE : undefined].filter((p): p is NotePart => Boolean(p));
  if (!parts.length) return undefined;
  const spoken = parts.some((p) => p.spoken) ? parts.map((p) => p.spoken ?? p.text).join(". ") : undefined;
  return { text: parts.map((p) => p.text).join(" · "), spoken, hidden: parts.some((p) => p.hidden), retry: parts.some((p) => p.retry) };
};
const dartString = (t: string): string => (t.includes("'") ? `"${t}"` : `'${t}'`);
const graphReact = (v: Values): string => {
  const empty = Boolean(NIGHT_NOTE[String(v.state)]);
  const off = ["cloud", "prime", "now"].filter((k) => !v[k]);
  if (v.curve !== "drawn") off.push("moon");
  const layers = off.length ? ` layers={{ ${off.map((k) => `${k}: false`).join(", ")} }}` : "";
  const rises = v.rise === "certified" ? "" : " moonRises={[]}";
  const plot = empty ? `<AppGraphEmpty${v.state === "loading" ? " loading" : ""} />` : `<AppConditionsGraph${layers}${rises} />`;
  const frame = `<AppGraphFrame>\n  ${plot}\n</AppGraphFrame>`;
  const note = graphNote(v, String(v.curve));
  if (!note) return frame;
  const spoken = note.spoken ? ` spoken="${note.spoken}"` : "";
  const pill = note.hidden
    ? `  {/* The spinner announces loading; the words are for the eye. */}\n  <span aria-hidden="true"><AppPill info quiet text="${note.text}" /></span>`
    : `  <AppPill info quiet id="graph-note" text="${note.text}"${spoken} />`;
  const retry = note.retry ? `\n  <AppBusyAction label="Retry" icon="replay" describedBy="graph-note" onClick={retry} />` : "";
  return `${frame}\n<div className="app-times-note">\n${pill}${retry}\n</div>`;
};
const graphFlutter = (v: Values): string => {
  const empty = Boolean(NIGHT_NOTE[String(v.state)]);
  const args = [
    v.cloud && "cloudCoverData: hourly",
    v.curve === "drawn" && "moonCurve: curve",
    v.rise === "certified" && "moonRises: rises, // certified rises only",
    v.prime && "primeViewWindow: window",
  ].filter(Boolean) as string[];
  const frame = empty
    ? `AstrGraphFrame(child: AstrGraphEmpty(${v.state === "loading" ? "loading: true" : ""}))`
    : `AstrGraphFrame(\n  child: ConditionsGraph(\n${args.map((a) => `    ${a},`).join("\n")}${args.length ? "\n" : ""}    startTime: start,\n    endTime: end,\n    location: place,\n  ),\n)${v.now ? "" : "\n// the NOW marker draws only when now is inside [start, end]"}`;
  const note = graphNote(v, String(v.curve));
  if (!note) return frame;
  const spoken = note.spoken ? `, spoken: ${dartString(note.spoken)}` : "";
  const pill = `AstrPill(${dartString(note.text)}, quiet: true, info: true${spoken})`;
  const retry = note.retry ? `\n    AstrBusyAction(label: 'Retry', icon: TablerIcons.rotate, onPressed: retry),` : "";
  return `${frame}\nWrap(\n  alignment: WrapAlignment.center,\n  crossAxisAlignment: WrapCrossAlignment.center,\n  spacing: AstrSpace.f13,\n  runSpacing: AstrSpace.f13,\n  children: <Widget>[\n    ${note.hidden ? `// The spinner announces loading; the words are for the eye.\n    ExcludeSemantics(child: ${pill}),` : `${pill},`}${retry}\n  ],\n)`;
};

/**
 * The graph region preview. A recoverable failure's Retry works, for the night and for the Moon's curve: pressed, the
 * region shows what a loading input shows, until the example reply, then the failure returns (useExampleRetry). A
 * night being retried is the night's Loading variant: the empty plot with its spinner and the hidden Loading… pill. A
 * curve being retried is a pending layer: the plot without the curve and no curve words in the pill.
 */
function ConditionsGraphPreview({ v }: { v: Values }) {
  const noteId = useId();
  const [retrying, setRetrying] = useExampleRetry();
  const shown: Values = !retrying ? v : NIGHT_NOTE[String(v.state)] ? { ...v, state: "loading" } : { ...v, curve: "pending" };
  const curve = String(shown.curve);
  const empty = Boolean(NIGHT_NOTE[String(shown.state)]);
  const note = graphNote(shown, curve);
  return (
    <div className="app-ui app-graph-region">
      <AppLegend items={[...GRAPH_LEGEND]} />
      <AppGraphFrame>
        {empty ? (
          <AppGraphEmpty loading={shown.state === "loading"} />
        ) : (
          <AppConditionsGraph
            layers={{ cloud: Boolean(v.cloud), moon: curve === "drawn", prime: Boolean(v.prime), now: Boolean(v.now) }}
            moonRises={v.rise === "certified" ? [MOON_RISE_MINUTES] : []}
          />
        )}
      </AppGraphFrame>
      {note && (
        <div className="app-times-note">
          {note.hidden ? (
            <span aria-hidden="true"><AppPill info quiet text={note.text} /></span>
          ) : (
            <AppPill info quiet id={noteId} text={note.text} spoken={note.spoken} />
          )}
          {note.retry && <AppBusyAction label="Retry" icon="replay" describedBy={noteId} onClick={() => setRetrying(true)} />}
        </div>
      )}
    </div>
  );
}

/** Example highlights, brightest first, and tonight's dark span. */
const HIGHLIGHT_WINDOW = "18:40 – 05:30";
const HIGHLIGHT_ROWS: AppHighlightItem[] = [
  { glyph: "planet", name: "Venus", detail: "Highest at 18:50, 12° up · magnitude −4.2" },
  { glyph: "planet", name: "Jupiter", detail: "Highest at 03:10, 58° up · magnitude −2.4" },
  { glyph: "planet", name: "Saturn", detail: "Highest at 22:30, 41° up · magnitude 0.6" },
];
const highlightRows = (v: Values): AppHighlightItem[] => (v.state === "data" ? HIGHLIGHT_ROWS.slice(0, Number(v.rows)) : []);

/** Example hero values for each state and cause. */
const HERO_CAUSE: Record<string, { title: string; cause: string }> = {
  light: { title: "Starry skies", cause: "Limited by light pollution" },
  cloud: { title: "Cloudy", cause: "Limited by cloud" },
  moon: { title: "Planets visible", cause: "Limited by the moon" },
  none: { title: "Milky Way visible", cause: "Nothing significant limits the sky" },
  haze: { title: "Few stars", cause: "Limited by haze" },
};
/** The partial disclosure when the aerosol input was defaulted: words only, one line after Best time and the note (UI-SPEC contract 5). */
const HERO_PARTIAL: Record<string, string> = {
  all: "Haze unavailable, assuming clear air",
  some: "Haze unavailable for some hours, assuming clear air",
};
/** Example Best time line: the observed place's local time, a plain hyphen with a space on each side (owner decision of 2026-11-22). */
const HERO_BEST_TIME = "Best time: 21:00 - 02:00";
/** Local limitations for the unavailable hero: copy from the Phase 10 contract, and the night's astronomy from Phase 11. */
const HERO_LIMITS: Record<string, { notes: string[]; retry: boolean }> = {
  time: { notes: ["Weather unavailable for this time"], retry: true },
  place: { notes: ["Weather unavailable"], retry: false },
  both: { notes: ["Weather unavailable for this time", "Light-pollution information is unavailable for this place."], retry: true },
  date: { notes: ["Date not supported"], retry: false },
  height: { notes: ["Needs verified height"], retry: false },
  night: { notes: ["Night unavailable"], retry: true },
};
const heroProps = (v: Record<string, unknown>): Record<string, string | number | boolean | string[]> => {
  const state = String(v.state) as AppHeroState;
  if (state === "loading") return { state };
  if (state === "unavailable") {
    const limit = HERO_LIMITS[String(v.limits)];
    return { state, notes: limit.notes };
  }
  if (state === "no-night") return { state };
  const c = HERO_CAUSE[String(v.cause)];
  // A Cloudy night never has a window (usable hours have cloud at most 0.70), so cloud never shows Best time.
  const partial = HERO_PARTIAL[String(v.partial)];
  return { title: c.title, cause: c.cause, ...(v.bestTime && v.cause !== "cloud" ? { bestTime: HERO_BEST_TIME } : {}), ...(partial ? { notes: [partial] } : {}) };
};
const heroRetry = (v: Record<string, unknown>) => v.state === "unavailable" && HERO_LIMITS[String(v.limits)].retry;
const heroReact = (v: Record<string, unknown>) =>
  `<AppSkyHero${Object.entries(heroProps(v)).map(([k, val]) => (Array.isArray(val) ? ` ${k}={[${val.map((n) => `"${n}"`).join(", ")}]}` : typeof val === "boolean" ? (val ? ` ${k}` : "") : ` ${k}="${val}"`)).join("")}${heroRetry(v) ? " onRetry={retry} retryBusy={retrying}" : ""} />`;
const heroFlutter = (v: Record<string, unknown>) =>
  `AstrSkyHero(\n${Object.entries(heroProps(v)).map(([k, val]) => (k === "state" ? `  state: AstrHeroState.${val === "no-night" ? "noNight" : val},` : Array.isArray(val) ? `  ${k}: <String>[${val.map((n) => `'${n}'`).join(", ")}],` : typeof val === "boolean" ? `  ${k}: ${val},` : `  ${k}: '${val}',`)).join("\n")}${heroRetry(v) ? "\n  onRetry: retry,\n  retryBusy: retrying," : ""}\n)`;

/** Example notes for the visibility card states. */
const visNote = (state: unknown): string | undefined =>
  state === "stale" ? "Updated 3 days ago" : state === "unavailable" ? "Offline" : undefined;

const ZONE_MPSAS = [22.0, 21.85, 21.6, 21.3, 20.9, 20.4, 19.8, 19.0, 18.2];
/** Phase angle in degrees (0 new, 180 full) for an illuminated percentage, on the waxing or the waning side. */
const moonAngle = (v: Values): number => {
  const a = Math.round((Math.acos(1 - 2 * (Number(v.lit) / 100)) * 180) / Math.PI);
  return v.side === "waning" ? (360 - a) % 360 : a;
};
/**
 * One example Moon card for each state. Loading pulses a decorative waning crescent beside the spinner, over Loading…. Unavailable
 * dims the new moon and says why in the pill, in short words with the full meaning spoken: an unsupported date has no
 * Retry, a failure that a new attempt can fix (the kernel could not be read) has one on the dimmed moon, and a failure
 * that would fail again has none. The phase is geocentric, so a missing observer height never withholds it.
 */
type MoonExample = { state: "data" | "loading" | "unavailable"; note?: string; spoken?: string; retry?: boolean };
const moonExample = (v: Values): MoonExample => {
  switch (v.state) {
    case "loading": return { state: "loading" };
    case "unsupported": return { state: "unavailable", note: "Not supported", spoken: "Moon phase not supported for this date" };
    case "failed": return { state: "unavailable", note: "Not available", spoken: "Moon phase not available", retry: true };
    case "failed-final": return { state: "unavailable", note: "Not available", spoken: "Moon phase not available" };
    default: return { state: "data" };
  }
};
const moonReact = (v: Values): string => {
  const m = moonExample(v);
  const state = m.state === "data" ? "" : `\n  state="${m.state}"`;
  const note = m.note ? `\n  note="${m.note}"\n  spoken="${m.spoken}"` : "";
  const retry = `${m.retry ? "\n  onRetry={retry}\n  retryBusy={retrying}" : ""}${v.press ? "\n  onClick={openMoon}" : ""}`;
  return `<AppMoonCard\n  angle={${moonAngle(v)}}\n  illumination={${Number(v.lit) / 100}}${state}${note}${retry}\n/>`;
};
const moonFlutter = (v: Values): string => {
  const m = moonExample(v);
  const state = m.state === "data" ? "" : `\n  state: AstrDataState.${m.state},`;
  const note = m.note ? `\n  note: '${m.note}',\n  spoken: '${m.spoken}',` : "";
  const retry = `${m.retry ? "\n  onRetry: retry,\n  retryBusy: retrying," : ""}${v.press ? "\n  onPressed: openMoon," : ""}`;
  return `AstrMoonCard(\n  angle: ${moonAngle(v)},\n  illumination: ${Number(v.lit) / 100},${state}${note}${retry}\n)${m.state === "data" ? ` // ${moonPhase(moonAngle(v)).label}` : ""}`;
};

/**
 * The Moon card preview. A recoverable failure's Retry works: pressed, the card is its Loading variant (the spinner,
 * the pulsing waning crescent and Loading…) until the example reply, then the failure returns (useExampleRetry).
 */
function MoonCardPreview({ v }: { v: Values }) {
  const m = moonExample(v);
  const [retrying, setRetrying] = useExampleRetry();
  const shown: MoonExample = m;
  return (
    <AppMoonCard
      angle={moonAngle(v)}
      illumination={Number(v.lit) / 100}
      state={shown.state}
      note={shown.note}
      spoken={shown.spoken}
      onRetry={shown.retry ? () => setRetrying(true) : undefined}
      retryBusy={retrying}
      onClick={v.press ? () => undefined : undefined}
    />
  );
}

const pascal = (s: string) => s[0].toUpperCase() + s.slice(1);
const ICONS: Record<string, string> = { moon: "TablerIcons.moon", cloud: "TablerIcons.cloud", graph: "TablerIcons.chartBar", compass: "TablerIcons.compass", search: "TablerIcons.search" };

/** Props that differ from the defaults, as JSX attributes. */
const attrs = (pairs: [string, unknown, unknown?][]): string =>
  pairs
    .filter(([, value, dflt]) => value !== dflt && value !== false && value !== undefined && value !== "")
    .map(([name, value]) => (value === true ? ` ${name}` : typeof value === "number" ? ` ${name}={${value}}` : ` ${name}="${value}"`))
    .join("");

/** Submit is offered on a single-line field; Enter in a multiline field is a new line. */
const textFieldSubmits = (v: Values): boolean => Boolean(v.submit) && v.kind !== "multiline";

/** The Text field with its submit action wired to a real handler: Enter, which a phone keyboard labels Search, reports the text once
 * in the pill, and the field keeps its text and its focus. Typing and Clear report nothing. */
export function TextFieldSubmitExample(props: ComponentProps<typeof AppTextField>) {
  const [sent, setSent] = useState<string[]>([]);
  return (
    <div className="flex w-full flex-col gap-f8">
      <AppTextField {...props} onSubmit={(text) => setSent((all) => [...all, text])} />
      <AppPill quiet text={sent.length === 0 ? "Press Enter to submit" : `Submitted ${sent.length} ${sent.length === 1 ? "time" : "times"}: ${sent[sent.length - 1] || "empty"}`} />
    </div>
  );
}

const textFieldLabel = (v: Values): string => (v.kind === "search" ? "Search objects" : v.kind === "email" ? "Email" : v.kind === "multiline" ? "Notes" : "Location");
const textFieldHint = (v: Values): string => (v.kind === "search" ? "Jupiter, M31, Orion" : v.kind === "email" ? "you@example.com" : v.kind === "multiline" ? "What did you see tonight?" : "Where are you observing from?");
const textFieldProps = (v: Values) => ({
  label: textFieldLabel(v),
  placeholder: textFieldHint(v),
  type: (v.kind === "multiline" ? "text" : v.kind) as "text" | "search" | "email",
  multiline: v.kind === "multiline",
  glyph: v.icon && v.kind !== "multiline" ? (v.kind === "search" ? ("search" as GlyphName) : ("pin" as GlyphName)) : undefined,
  help: v.help && v.state !== "error" ? "Shown under the field" : undefined,
  error: v.state === "error" ? "This value is not valid" : undefined,
  size: v.size === "sm" ? ("sm" as const) : undefined,
  tone: v.tone as Tone,
  disabled: v.state === "disabled",
  ...(textFieldClears(v) ? { clearable: true, defaultValue: textFieldSample(v) } : {}),
});
/** The clear button is offered on a single-line field at the default size only. */
const textFieldClears = (v: Values): boolean => Boolean(v.clearable) && v.kind !== "multiline" && v.size !== "sm";
const textFieldSample = (v: Values): string => (v.kind === "search" ? "Jupiter" : v.kind === "email" ? "observer@example.com" : "Kielder Forest");
const textFieldAttrs = (v: Values): string => {
  const p = textFieldProps(v);
  return `${attrs([["label", p.label, ""], ["type", p.type, "text"], ["placeholder", p.placeholder, ""], ["glyph", p.glyph ?? "", ""], ["help", p.help ?? "", ""], ["error", p.error ?? "", ""], ["size", p.size ?? "", ""], ["tone", p.tone, "deep-space"]])}${p.multiline ? " multiline" : ""}${p.disabled ? " disabled" : ""}${textFieldClears(v) ? ` clearable defaultValue="${textFieldSample(v)}"` : ""}${textFieldSubmits(v) ? " onSubmit={(text) => search(text)}" : ""}`;
};

function CloudBarPreview({ value, state, retryOffered, narrow, aqi, press }: { value: number; state: "data" | "loading" | "error"; retryOffered: boolean; narrow: boolean; aqi: AqiExample | null; press: boolean }) {
  const [retried, setRetried] = useState(false);
  // A pressed AQI Retry draws exactly the loading foot (no note, no Retry) until the example reply, then the failure returns.
  const [aqiRetrying, setAqiRetrying] = useExampleRetry();
  const foot: AppCloudAqi | undefined = aqi ? { state: aqi.state, value: aqi.value, note: aqi.note, onRetry: aqi.retry ? () => setAqiRetrying(true) : undefined, retryBusy: aqiRetrying } : undefined;
  const bar = <AppCloudBar value={value} state={retried ? "data" : state} message="Weather unavailable" onRetry={retryOffered ? () => setRetried(true) : undefined} aqi={foot} onClick={press ? () => undefined : undefined} />;
  return narrow ? <AppFrame width="f233">{bar}</AppFrame> : bar;
}

/** The cloud bar in a column no wider than AstrLayout.w233: the error group wraps and stays at the trailing edge. */
const cloudBarNarrow = (code: string, narrow: unknown, dart: boolean): string =>
  narrow ? (dart ? `SizedBox(\n  width: AstrLayout.w233,\n  child: ${code.replace(/\n/g, "\n  ")},\n)` : `<AppFrame width="f233">\n  ${code.replace(/\n/g, "\n  ")}\n</AppFrame>`) : code;

/** The cloud bar's code for both tabs: one line as before, and one argument per line once the AQI foot is on. */
const cloudBarCode = (v: Values, dart: boolean): string => {
  const args = dart
    ? v.state === "data" ? [`value: ${v.value}`] : v.state === "loading" ? ["value: null", "state: AstrCloudBarState.loading"] : ["value: null", "state: AstrCloudBarState.error", "message: 'Weather unavailable'", ...(v.retry ? ["onRetry: retry"] : [])]
    : v.state === "data" ? [`value={${v.value}}`] : v.state === "loading" ? ["value={null}", 'state="loading"'] : ["value={null}", 'state="error"', 'message="Weather unavailable"', ...(v.retry ? ["onRetry={retry}"] : [])];
  if (v.press) args.push(dart ? "onPressed: openAtmospherics" : "onClick={openAtmospherics}");
  const aqi = aqiExample(v);
  if (!aqi) return dart ? `AstrCloudBar(${args.join(", ")})` : `<AppCloudBar ${args.join(" ")} />`;
  args.push(dart ? `aqi: ${aqiDart(aqi)}` : `aqi=${aqiReact(aqi)}`);
  return dart ? `AstrCloudBar(\n${args.map((a) => `  ${a},`).join("\n")}\n)` : `<AppCloudBar\n${args.map((a) => `  ${a}`).join("\n")}\n/>`;
};

/** The hero inside Home's hero region: at least the golden minor share (38.2 percent) of the scrolling viewport, content centred. */
const heroRegion = (code: string, region: unknown, dart: boolean): string =>
  region ? (dart ? `AstrHeroRegion(\n  viewportHeight: viewport, // the scrolling viewport, measured\n  child: ${code.replace(/\n/g, "\n  ")},\n)` : `<AppHeroRegion>\n  ${code}\n</AppHeroRegion>`) : code;

/** One object the example searches: a few rows of the bundled Popular metadata the app's Objects search reads, with the Astr ID the ledger binds to each. */
type ObjectRow = { id: string; name: string; kind: string; family: string; mag?: number; aliases: { key: string; display: string }[] };
const OBJECTS_FIXTURE: ObjectRow[] = [
  { id: "1GMVV6V4PFJQB", name: "Sirius", kind: "Star", family: "Stars", mag: -1.46, aliases: [] },
  { id: "35K179RH9EJ13", name: "Andromeda Galaxy (M31)", kind: "Galaxy", family: "Deep sky", mag: 3.44, aliases: [{ key: "M31", display: "M31" }, { key: "NGC224", display: "NGC 224" }] },
  { id: "1Z1Z4AEDC0BPT", name: "Orion Nebula (M42)", kind: "Nebula", family: "Deep sky", mag: 4, aliases: [{ key: "M42", display: "M42" }, { key: "NGC1976", display: "NGC 1976" }] },
];

/** The station is in no group of Popular; only its three exact names find it. */
const ISS_ROW: ObjectRow = { id: "3HMYRPXSJMQGP", name: "International Space Station", kind: "Satellite", family: "Satellites", aliases: [{ key: "NORAD25544", display: "NORAD 25544" }] };

/** ASCII case and ASCII spacing are ignored; nothing else is. The web twin of the app's `normaliseAliasKey` for a name. */
const nameKey = (text: string): string => text.replace(/[A-Z]/g, (c) => c.toLowerCase()).split(/[\t\n\v\f\r ]+/).filter(Boolean).join(" ");

/** The same text as a designation key: upper case, no spacing (`NGC 224` is `NGC224`). */
const designationKey = (text: string): string => text.replace(/[a-z]/g, (c) => c.toUpperCase()).replace(/[\t\n\v\f\r ]+/g, "");

const ISS_NAMES = ["iss", "international space station", "norad 25544"];
const FAMILY_ORDER = ["Stars", "Deep sky", "Solar system", "Small bodies", "Satellites"];

/** Local matching, the web twin of the app's `CatalogueSearch.search`: the whole name or a letter-led designation first, then the start of either, then the start of one word. Nothing is fuzzy and no bare number names anything. */
function searchObjects(query: string) {
  const typed = nameKey(query);
  if (!typed) return [];
  const letterLed = /^[A-Za-z]/.test(query.trim());
  const typedDesignation = designationKey(query);
  const found: { row: ObjectRow; rank: number; alias?: string }[] = [];
  for (const row of OBJECTS_FIXTURE) {
    const name = nameKey(row.name);
    const words = name.split(" ").map((w) => w.replace(/^[([]+/, "")).filter(Boolean);
    const exactAlias = letterLed ? row.aliases.find((a) => a.key === typedDesignation) : undefined;
    const prefixAlias = letterLed ? row.aliases.find((a) => a.key.startsWith(typedDesignation)) : undefined;
    if (name === typed) found.push({ row, rank: 0 });
    else if (exactAlias) found.push({ row, rank: 0, alias: exactAlias.display });
    else if (name.startsWith(typed)) found.push({ row, rank: 1 });
    else if (prefixAlias) found.push({ row, rank: 1, alias: prefixAlias.display });
    else if (words.some((w) => w.startsWith(typed))) found.push({ row, rank: 2 });
  }
  if (ISS_NAMES.includes(typed)) found.push({ row: ISS_ROW, rank: 0 });
  found.sort((a, b) => a.rank - b.rank);
  return FAMILY_ORDER.map((family) => ({ family, rows: found.filter((f) => f.row.family === family) })).filter((g) => g.rows.length > 0);
}

/** The Popular rows in their families, in the fixed group order, the web twin of the app's `CatalogueSearch.popular`. */
const popularGroups = () => FAMILY_ORDER.map((family) => ({ family, rows: OBJECTS_FIXTURE.filter((row) => row.family === family).map((row) => ({ row, alias: undefined as string | undefined })) })).filter((g) => g.rows.length > 0);

/** The Objects search, composed from the Text field, the Section header and the List row. Results follow every edit at once and
 * read no network; a match is only a row, and the page opens when a row is pressed. With nothing typed the field lists the Recents
 * (newest first, left out when there are none) and then Popular under its families. */
export function ObjectsSearchExample({ initial = "", recents = [] }: { initial?: string; recents?: string[] }) {
  const [query, setQuery] = useState(initial);
  const [opened, setOpened] = useState<string | null>(null);
  const typed = query.trim() !== "";
  const groups = typed ? searchObjects(query) : popularGroups();
  const recentRows = recents.flatMap((id) => [...OBJECTS_FIXTURE, ISS_ROW].filter((row) => row.id === id));
  const rowFor = (row: ObjectRow, alias?: string) => {
    const lead = alias ?? row.aliases[0]?.display;
    return (
      <AppListRow key={row.id} title={row.name} subtitle={lead ? `${lead} \u00b7 ${row.kind}` : row.kind}
        trailing={<>{row.mag !== undefined && <AppPill text={`Mag ${row.mag.toFixed(1)}`} />}<Glyph name="chevron-right" /></>} onClick={() => setOpened(row.id)} />
    );
  };
  return (
    <div className="flex w-full max-w-f377 flex-col gap-f8">
      <AppTextField label="Search the catalogue" glyph="search" placeholder="Name, ID or designation" clearable value={query}
        onChange={(text) => { setQuery(text); setOpened(null); }} help="Searches Popular objects" />
      {typed && groups.length === 0 && <AppPill info quiet text="No match in Popular objects" />}
      {!typed && recentRows.length > 0 && (
        <div className="flex flex-col gap-f8">
          <AppSectionHeader label="Recents" />
          {recentRows.map((row) => rowFor(row))}
        </div>
      )}
      {!typed && <AppSectionHeader label="Popular" />}
      {groups.map(({ family, rows }) => (
        <div key={family} className="flex flex-col gap-f8">
          <AppSectionHeader label={family} />
          {rows.map(({ row, alias }) => rowFor(row, alias))}
        </div>
      ))}
      {opened && <AppPill quiet text={`Opens /catalog/${opened}`} />}
    </div>
  );
}

/** Two Recents, newest first: the Andromeda Galaxy, then the station. */
const RECENT_IDS = ["35K179RH9EJ13", "3HMYRPXSJMQGP"];

/** The query each state of the search example starts with. */
const SEARCH_QUERY: Record<string, string> = { empty: "", recents: "", alias: "M31", ngc: "NGC 224", name: "Andromeda", iss: "ISS", norad: "NORAD 25544", "no-match": "25544" };

const CONFIGS: Record<string, Config> = {
  "icon-tile": {
    controls: [
      { kind: "segment", key: "glyph", label: "Glyph", options: opts("moon", "cloud", "graph", "compass", "search") },
      { kind: "segment", key: "tone", label: "Tone", options: TONES },
      { kind: "segment", key: "size", label: "Size", options: [{ value: "sm", label: "Small" }, { value: "md", label: "Medium" }, { value: "lg", label: "Large" }] },
      { kind: "segment", key: "state", label: "State", options: opts("default", "selected", "disabled", "decorative") },
    ],
    initial: { glyph: "moon", tone: "deep-space", size: "md", state: "default" },
    preview: (v) => (
      <AppIconTile glyph={v.glyph as GlyphName} tone={tone(v)} size={v.size === "md" ? undefined : (v.size as "sm" | "lg")} label={String(v.glyph)} pressed={v.state === "selected" ? true : undefined} disabled={v.state === "disabled"} decorative={v.state === "decorative"} />
    ),
    react: (v) => `<AppIconTile glyph="${v.glyph}" label="${pascal(String(v.glyph))}"${attrs([["tone", v.tone, "deep-space"], ["size", v.size, "md"]])}${v.state === "selected" ? " pressed" : v.state === "disabled" ? " disabled" : v.state === "decorative" ? " decorative" : ""} />`,
    flutter: (v) =>
      `AstrGlassTile(\n  icon: ${ICONS[String(v.glyph)]},\n  label: '${pascal(String(v.glyph))}',\n${v.tone !== "deep-space" ? `  tone: AstrTone.${dartTone(v.tone as Tone)},\n` : ""}${v.size !== "md" ? `  size: AstrTileSize.${v.size},\n` : ""}${v.state === "selected" ? "  selected: true,\n" : ""}${v.state === "decorative" ? "  decorative: true,\n)" : `  onPressed: ${v.state === "disabled" ? "null" : "() {}"},\n)`}`,
  },
  button: {
    controls: [
      { kind: "segment", key: "variant", label: "Variant", options: opts("filled", "glass", "outline") },
      { kind: "segment", key: "tone", label: "Tone", options: TONES },
      { kind: "segment", key: "size", label: "Size", options: [{ value: "md", label: "Medium" }, { value: "sm", label: "Small" }] },
      { kind: "toggle", key: "icon", label: "Icon" },
      { kind: "toggle", key: "disabled", label: "Disabled" },
      { kind: "toggle", key: "selected", label: "Selected (glass)" },
      { kind: "toggle", key: "wrapLabel", label: "Wrap recovery label" },
      { kind: "toggle", key: "rounded", label: "Rounded (beside tiles)" },
    ],
    initial: { variant: "filled", tone: "deep-space", size: "md", icon: true, disabled: false, selected: false, wrapLabel: false, rounded: false },
    preview: (v) => (
      <AppButton glyph={v.icon ? "compass" : undefined} tone={tone(v)} variant={v.variant as "filled"} size={v.size === "sm" ? "sm" : undefined} disabled={Boolean(v.disabled)} selected={Boolean(v.selected)} wrapLabel={Boolean(v.wrapLabel)} rounded={Boolean(v.rounded)}>
        {v.wrapLabel ? "Choose last known Location" : "Explore"}
      </AppButton>
    ),
    react: (v) => `<AppButton${attrs([["glyph", v.icon ? "compass" : "", ""], ["tone", v.tone, "deep-space"], ["variant", v.variant, "filled"], ["size", v.size, "md"], ["disabled", v.disabled], ["selected", v.variant === "glass" && v.selected], ["wrapLabel", v.wrapLabel], ["rounded", v.rounded]])}>${v.wrapLabel ? "Choose last known Location" : "Explore"}</AppButton>`,
    flutter: (v) =>
      `AstrGlassButton(\n  label: '${v.wrapLabel ? "Choose last known Location" : "Explore"}',\n${v.icon ? "  icon: TablerIcons.compass,\n" : ""}${v.tone !== "deep-space" ? `  tone: AstrTone.${dartTone(v.tone as Tone)},\n` : ""}${v.variant !== "filled" ? `  variant: AstrButtonVariant.${v.variant},\n` : ""}${v.size === "sm" ? "  compact: true,\n" : ""}${v.variant === "glass" && v.selected ? "  selected: true,\n" : ""}${v.wrapLabel ? "  wrapLabel: true,\n" : ""}${v.rounded ? "  rounded: true,\n" : ""}  onPressed: ${v.disabled ? "null" : "() {}"},\n)`,
  },
  "text-field": {
    controls: [
      { kind: "segment", key: "kind", label: "Type", options: [{ value: "text", label: "Text" }, { value: "search", label: "Search" }, { value: "email", label: "Email" }, { value: "multiline", label: "Multiline" }] },
      { kind: "segment", key: "size", label: "Size", options: [{ value: "md", label: "Medium" }, { value: "sm", label: "Small" }] },
      { kind: "segment", key: "state", label: "State", options: opts("default", "error", "disabled") },
      { kind: "segment", key: "tone", label: "Focus tone", options: TONES },
      { kind: "toggle", key: "icon", label: "Icon" },
      { kind: "toggle", key: "help", label: "Help text" },
      { kind: "toggle", key: "clearable", label: "Clear button" },
      { kind: "toggle", key: "submit", label: "Submit action" },
      { kind: "segment", key: "lookup", label: "Objects search", options: [{ value: "off", label: "Off" }, { value: "empty", label: "Empty" }, { value: "recents", label: "Empty with Recents" }, { value: "alias", label: "M31" }, { value: "ngc", label: "NGC 224" }, { value: "name", label: "Name prefix" }, { value: "iss", label: "ISS" }, { value: "norad", label: "NORAD number" }, { value: "no-match", label: "No match" }] },
    ],
    initial: { kind: "text", size: "md", state: "default", tone: "deep-space", icon: true, help: true, clearable: true, submit: false, lookup: "off" },
    preview: (v) => v.lookup === "off" ? (textFieldSubmits(v) ? <TextFieldSubmitExample key={`${v.kind}-${textFieldClears(v)}-submit`} {...textFieldProps(v)} /> : <AppTextField key={`${v.kind}-${textFieldClears(v)}`} {...textFieldProps(v)} />) : <ObjectsSearchExample key={String(v.lookup)} initial={SEARCH_QUERY[String(v.lookup)]} recents={v.lookup === "recents" ? RECENT_IDS : undefined} />,
    react: (v) => v.lookup !== "off" ? `<ObjectsSearchExample${v.lookup === "recents" ? " recents={[\"35K179RH9EJ13\", \"3HMYRPXSJMQGP\"]}" : v.lookup === "empty" ? "" : ` initial="${SEARCH_QUERY[String(v.lookup)]}"`} />` : `<AppTextField${textFieldAttrs(v)} />`,
    flutter: (v) => v.lookup !== "off" ? `final CatalogueSearch search = ref.watch(catalogueSearchProvider);\n// Nothing typed: Recents, newest first, then Popular. Every edit: the answer is in the same frame, from the device alone, and nothing is opened.\nfinal List<CatalogueSearchGroup> groups = search.search(query);\n// A row opens its page only when it is pressed.\nhelperText: ${v.lookup === "no-match" ? "'No match in Popular objects'" : "'Searches Popular objects'"},\nAstrListRow(title: hit.name, subtitle: hit.subtitle, semanticLabel: hit.spoken, trailingIcon: TablerIcons.chevronRight, onPressed: () => context.push('/catalog/\${hit.routeKey}')),` :
      `AstrGlassTextField(\n  label: '${textFieldLabel(v)}',\n${textFieldClears(v) ? `  controller: TextEditingController(text: '${textFieldSample(v)}'),\n` : ""}  hintText: '${textFieldHint(v)}',\n${v.help && v.state !== "error" ? "  helperText: 'Shown under the field',\n" : ""}${v.state === "error" ? "  errorText: 'This value is not valid',\n" : ""}${v.icon && v.kind !== "multiline" ? `  icon: ${v.kind === "search" ? "TablerIcons.search" : "TablerIcons.mapPin"},\n` : ""}${v.tone !== "deep-space" ? `  tone: AstrTone.${dartTone(v.tone as Tone)},\n` : ""}${v.size === "sm" ? "  compact: true,\n" : ""}${v.kind === "multiline" ? "  maxLines: 3,\n" : ""}${v.state === "disabled" ? "  enabled: false,\n" : ""}${textFieldClears(v) ? "  clearable: true,\n  clearIcon: TablerIcons.x,\n" : ""}${textFieldSubmits(v) ? "  onSubmitted: (String text) => search(text),\n  // The keyboard action is Search; the field keeps focus and its text.\n" : ""})`,
  },
  "nav-bar": {
    controls: [
      { kind: "segment", key: "variant", label: "Variant", options: [{ value: "bottom", label: "Bottom bar" }, { value: "top", label: "Top bar" }] },
      { kind: "segment", key: "active", label: "Active tab", options: [{ value: "home", label: "Home" }, { value: "objects", label: "Objects" }, { value: "forecast", label: "Forecast" }, { value: "settings", label: "Settings" }] },
      { kind: "toggle", key: "action", label: "Centre action" },
      { kind: "toggle", key: "longName", label: "Long place name (top bar)" },
    ],
    initial: { variant: "bottom", active: "home", action: true, longName: false },
    column: true,
    preview: (v) => <AppNavBar key={`${v.variant}-${v.active}-${v.action}-${v.longName}`} variant={v.variant as "bottom"} active={v.active as NavTab} action={Boolean(v.action)} location={v.longName ? LONG_PLACE : undefined} />,
    react: (v) => `<AppNavBar${attrs([["variant", v.variant, "bottom"], ["active", v.active, "home"], ["action", v.action ? "" : "false", ""]]).replace(' action="false"', " action={false}")} />`,
    flutter: (v) =>
      v.variant === "bottom"
        ? `AstrNavBar(\n  tabs: navTabs, // Home, Objects, Forecast, Settings\n  currentIndex: ${["home", "objects", "forecast", "settings"].indexOf(String(v.active))},\n  onSelect: (int i) {},${v.action ? "\n  actionIcon: TablerIcons.mapStar,\n  actionLabel: 'Sky map',\n  onAction: () {}," : ""}\n)`
        : `AstrTopBar(\n  location: '${v.longName ? LONG_PLACE : "Current Location"}', // one line; ends in an ellipsis when it does not fit\n  date: 'Oct 10',\n  logo: const AssetImage('assets/icons/astr/logo.png'),\n  locationIcon: TablerIcons.mapPin,\n  previousIcon: TablerIcons.chevronLeft,\n  nextIcon: TablerIcons.chevronRight,\n)`,
  },
  toggle: {
    controls: [
      { kind: "segment", key: "tone", label: "Tone", options: TONES },
      { kind: "segment", key: "size", label: "Size", options: [{ value: "md", label: "Medium" }, { value: "sm", label: "Small" }] },
      { kind: "toggle", key: "on", label: "On" },
      { kind: "toggle", key: "disabled", label: "Disabled" },
    ],
    initial: { tone: "deep-space", size: "md", on: true, disabled: false },
    preview: (v) => <AppToggle key={`${v.on}`} label="Cloud cover" tone={tone(v)} size={v.size === "sm" ? "sm" : undefined} defaultChecked={Boolean(v.on)} disabled={Boolean(v.disabled)} />,
    react: (v) => `<AppToggle label="Cloud cover"${attrs([["tone", v.tone, "deep-space"], ["size", v.size === "sm" ? "sm" : "", ""], ["defaultChecked", v.on], ["disabled", v.disabled]])} />`,
    flutter: (v) => `AstrGlassToggle(\n  value: ${v.on},\n  onChanged: ${v.disabled ? "null" : "(bool on) {}"},\n  label: 'Cloud cover',\n${v.tone !== "deep-space" ? `  tone: AstrTone.${dartTone(v.tone as Tone)},\n` : ""}${v.size === "sm" ? "  compact: true,\n" : ""})`,
  },
  "cloud-bar": {
    controls: [
      { kind: "segment", key: "state", label: "State", options: opts("data", "loading", "error") },
      { kind: "range", key: "value", label: "Cloud cover", min: 0, max: 100, unit: "%" },
      { kind: "toggle", key: "retry", label: "Retry offered" },
      { kind: "segment", key: "aqi", label: "AQI", options: [{ value: "off", label: "Off" }, { value: "data", label: "Data" }, { value: "stale", label: "Stale" }, { value: "loading", label: "Loading" }, { value: "unavailable", label: "Unavailable" }, { value: "unsupported", label: "Date not supported" }] },
      { kind: "range", key: "aqiValue", label: "US AQI", min: 0, max: 500 },
      { kind: "toggle", key: "aqiRetry", label: "AQI Retry offered" },
      { kind: "toggle", key: "narrow", label: "Narrow column" },
      { kind: "toggle", key: "press", label: "Pressable" },
    ],
    initial: { state: "data", value: 45, retry: true, aqi: "data", aqiValue: 42, aqiRetry: true, narrow: false, press: false },
    // A new choice starts a fresh example, so a pressed Retry does not carry over.
    preview: (v) => <CloudBarPreview key={`${v.state}-${v.retry}-${v.aqi}-${v.aqiRetry}-${v.narrow}`} value={Number(v.value)} state={v.state as "data" | "loading" | "error"} retryOffered={Boolean(v.retry)} narrow={Boolean(v.narrow)} aqi={aqiExample(v)} press={Boolean(v.press)} />,
    react: (v) => cloudBarNarrow(cloudBarCode(v, false), v.narrow, false),
    flutter: (v) => cloudBarNarrow(cloudBarCode(v, true), v.narrow, true),
  },
  "visibility-card": {
    controls: [
      { kind: "segment", key: "state", label: "State", options: [{ value: "data", label: "Data" }, { value: "stale", label: "Stale" }, { value: "loading", label: "Loading" }, { value: "unavailable", label: "Unavailable" }] },
      { kind: "range", key: "zone", label: "Astr zone", min: 1, max: 9 },
      { kind: "toggle", key: "press", label: "Pressable" },
    ],
    initial: { state: "data", zone: 5, press: false },
    preview: (v) => <AppVisibilityCard zone={Number(v.zone)} mpsas={ZONE_MPSAS[Number(v.zone) - 1]} state={v.state as AppDataState} note={visNote(v.state)} onClick={v.press ? () => undefined : undefined} />,
    react: (v) => `<AppVisibilityCard zone={${v.zone}} mpsas={${ZONE_MPSAS[Number(v.zone) - 1]}}${v.state === "data" ? "" : ` state="${v.state}"`}${visNote(v.state) ? ` note="${visNote(v.state)}"` : ""}${v.press ? " onClick={openAtmospherics}" : ""} />`,
    flutter: (v) => `AstrVisibilityCard(zone: ${v.zone}, mpsas: ${ZONE_MPSAS[Number(v.zone) - 1]}${v.state === "data" ? "" : `, state: AstrDataState.${v.state}`}${visNote(v.state) ? `, note: '${visNote(v.state)}'` : ""}${v.press ? ", onPressed: openAtmospherics" : ""})`,
  },
  "moon-card": {
    controls: [
      { kind: "segment", key: "state", label: "State", options: [{ value: "data", label: "Data" }, { value: "loading", label: "Loading" }, { value: "unsupported", label: "Date not supported" }, { value: "failed", label: "Failed, recoverable" }, { value: "failed-final", label: "Failed, not recoverable" }] },
      { kind: "segment", key: "side", label: "Cycle", options: [{ value: "waxing", label: "Waxing" }, { value: "waning", label: "Waning" }] },
      { kind: "range", key: "lit", label: "Illuminated", min: 0, max: 100, unit: "%" },
      { kind: "toggle", key: "press", label: "Pressable" },
    ],
    initial: { state: "data", side: "waxing", lit: 85, press: false },
    // A new choice starts a fresh example, so a pressed Retry does not carry over.
    preview: (v) => <MoonCardPreview key={`${v.state}`} v={v} />,
    react: moonReact,
    flutter: moonFlutter,
  },
  "conditions-card": {
    controls: [
      { kind: "segment", key: "night", label: "Night", options: [{ value: "clear", label: "Clear" }, { value: "cloudy", label: "Cloudy" }, { value: "polar", label: "Polar summer" }] },
      { kind: "range", key: "cloud", label: "Cloud cover", min: 0, max: 100, unit: "%" },
      { kind: "segment", key: "times", label: "Times", options: [{ value: "data", label: "Both events" }, { value: "absent", label: "One crossing" }, { value: "whole-day", label: "Stays above" }, { value: "partial", label: "Indeterminate" }, { value: "two", label: "Two missing" }, { value: "unsupported", label: "Date not supported" }, { value: "height", label: "Height required" }, { value: "failed", label: "Failed, recoverable" }, { value: "failed-final", label: "Failed, not recoverable" }, { value: "loading", label: "Loading" }] },
      { kind: "segment", key: "date", label: "Date", options: [{ value: "today", label: "The place's today" }, { value: "other", label: "Another date" }] },
      { kind: "toggle", key: "aqi", label: "AQI foot" },
    ],
    initial: { night: "clear", cloud: 12, times: "data", date: "today", aqi: false },
    // A new choice starts a fresh example, so a pressed Retry does not carry over.
    preview: (v) => <ConditionsCardPreview key={`${v.night}-${v.times}-${v.date}-${v.aqi}`} v={v} />,
    react: conditionsReact,
    flutter: conditionsFlutter,
  },
  "sky-hero": {
    controls: [
      { kind: "segment", key: "state", label: "State", options: [{ value: "data", label: "Data" }, { value: "loading", label: "Loading" }, { value: "unavailable", label: "Unavailable" }, { value: "no-night", label: "No night" }] },
      { kind: "segment", key: "cause", label: "Cause", options: [{ value: "light", label: "Light" }, { value: "cloud", label: "Cloud" }, { value: "moon", label: "Moon" }, { value: "none", label: "None" }, { value: "haze", label: "Haze" }] },
      { kind: "segment", key: "partial", label: "Partial note", options: [{ value: "none", label: "None" }, { value: "all", label: "All hours defaulted" }, { value: "some", label: "Some hours defaulted" }] },
      { kind: "segment", key: "limits", label: "Limitation", options: [{ value: "time", label: "Weather time" }, { value: "place", label: "Unsupported" }, { value: "both", label: "Two" }, { value: "date", label: "Date" }, { value: "height", label: "Height" }, { value: "night", label: "Night" }] },
      { kind: "toggle", key: "bestTime", label: "Best time" },
      { kind: "toggle", key: "region", label: "In Home's hero region" },
    ],
    initial: { state: "data", cause: "light", partial: "none", limits: "time", bestTime: true, region: false },
    // A new choice starts a fresh example.
    preview: (v) => <SkyHeroPreview key={`${v.state}-${v.limits}-${v.partial}`} v={v} />,
    react: (v) => heroRegion(heroReact(v), v.region, false),
    flutter: (v) => heroRegion(heroFlutter(v), v.region, true),
  },
  highlights: {
    controls: [
      { kind: "segment", key: "state", label: "State", options: [{ value: "data", label: "Data" }, { value: "loading", label: "Loading" }, { value: "empty", label: "Empty" }, { value: "unavailable", label: "Unavailable" }, { value: "no-night", label: "No night" }] },
      { kind: "segment", key: "rows", label: "Rows", options: opts("1", "2", "3") },
    ],
    initial: { state: "data", rows: "3" },
    preview: (v) => <AppHighlights state={v.state as AppHighlightsState} window={v.state === "data" ? HIGHLIGHT_WINDOW : undefined} items={highlightRows(v)} />,
    react: (v) =>
      v.state === "data"
        ? `<AppHighlights window="${HIGHLIGHT_WINDOW}" items={[\n${highlightRows(v).map((i) => `  { glyph: "${i.glyph}", name: "${i.name}", detail: "${i.detail}" },`).join("\n")}\n]} />`
        : `<AppHighlights state="${v.state}" />`,
    flutter: (v) =>
      v.state === "data"
        ? `AstrHighlights(\n  window: '${HIGHLIGHT_WINDOW}',\n  items: <AstrHighlight>[\n${highlightRows(v).map((i) => `    AstrHighlight(icon: TablerIcons.${i.glyph}, name: '${i.name}', detail: '${i.detail}', onPressed: open),`).join("\n")}\n  ],\n)`
        : `AstrHighlights(state: AstrHighlightsState.${v.state === "no-night" ? "noNight" : v.state})`,
  },
  "sky-state": {
    controls: [{ kind: "segment", key: "state", label: "State", options: [{ value: "milkyWayVisible", label: "Milky Way" }, { value: "starrySkies", label: "Starry" }, { value: "planetsVisible", label: "Planets" }, { value: "fewStars", label: "Few stars" }, { value: "cloudy", label: "Cloudy" }, { value: "tooMuchLight", label: "Too much light" }] }],
    initial: { state: "starrySkies" },
    preview: (v) => <AppSkyState state={v.state as SkyStateKey} />,
    react: (v) => `<AppSkyState state="${v.state}" />`,
    flutter: (v) => `AstrSkyBackground(image: const AssetImage('assets/img/${SKY_IMAGE[String(v.state)]}.jpg'))`,
  },
  "conditions-graph": {
    controls: [
      { kind: "segment", key: "state", label: "Night", options: [{ value: "data", label: "Night" }, { value: "loading", label: "Loading" }, { value: "polar", label: "No night" }, { value: "unsupported", label: "Date not supported" }, { value: "height", label: "Height required" }, { value: "failed", label: "Failed, recoverable" }, { value: "failed-final", label: "Failed, not recoverable" }] },
      { kind: "segment", key: "rise", label: "Moon rise", options: [{ value: "certified", label: "Certified" }, { value: "uncertified", label: "Not certified, selected date" }, { value: "late", label: "Not certified, after midnight" }] },
      { kind: "segment", key: "curve", label: "Moon altitude", options: [{ value: "drawn", label: "Drawn" }, { value: "unsupported", label: "Not supported" }, { value: "failed", label: "Failed, recoverable" }] },
      { kind: "toggle", key: "cloud", label: "Cloud cover" },
      { kind: "toggle", key: "prime", label: "Prime view" },
      { kind: "toggle", key: "now", label: "Now" },
    ],
    initial: { state: "data", rise: "certified", curve: "drawn", cloud: true, prime: true, now: true },
    column: true,
    // A new choice starts a fresh example, so a pressed Retry does not carry over.
    preview: (v) => <ConditionsGraphPreview key={`${v.state}-${v.curve}-${v.rise}`} v={v} />,
    react: graphReact,
    flutter: graphFlutter,
  },
  "object-graph": {
    showControl: (key, v) => (v.variant !== "pass" && v.variant !== "path") || key === "variant",
    controls: [
      { kind: "segment", key: "variant", label: "Variant", options: [{ value: "visibility", label: "Visibility" }, { value: "altitude", label: "Altitude" }, { value: "pass", label: "Pass preview" }, { value: "path", label: "Sky path" }] },
      { kind: "segment", key: "object", label: "Object", options: [{ value: "high", label: "High object" }, { value: "low", label: "Low object" }, { value: "late", label: "Late riser" }] },
      { kind: "segment", key: "tone", label: "Highlight", options: TONES },
      { kind: "toggle", key: "horizon", label: "Horizon view" },
      { kind: "segment", key: "graph", label: "Graph state", options: [{ value: "data", label: "Full plot" }, { value: "curve-only", label: "Curve only" }, { value: "no-marker", label: "Moonrise unavailable" }, { value: "single-marker", label: "Single moonrise" }, { value: "moon-failed", label: "Moon curve failed" }, { value: "loading", label: "Calculating" }, { value: "no-night", label: "No night" }, { value: "empty", label: "Empty curve" }, { value: "unsupported", label: "Date not supported" }, { value: "height", label: "Height required" }, { value: "failed", label: "Recoverable failure" }, { value: "failed-final", label: "Final failure" }] },
      { kind: "segment", key: "times", label: "Rise and set", options: [{ value: "data", label: "Both times" }, { value: "absent", label: "No set" }, { value: "indeterminate", label: "Set unavailable" }, { value: "whole-day", label: "Stays up" }, { value: "loading", label: "Loading" }, { value: "unsupported", label: "Date not supported" }, { value: "height", label: "Height required" }, { value: "failed", label: "Failed, recoverable" }, { value: "failed-final", label: "Failed, not recoverable" }, { value: "no-position", label: "No sky position" }] },
    ],
    initial: { variant: "visibility", object: "high", tone: "deep-space", horizon: false, times: "data", graph: "data" },
    column: true,
    // A new choice starts a fresh example, so a pressed Retry does not carry over.
    preview: (v) => v.variant === "path" ? <SkyPathExample /> : v.variant === "pass" ? <PassGraphExample /> : <ObjectGraphPreview key={`${v.times}-${v.graph}`} v={v} />,
    react: (v) => v.variant === "path" ? "<AppPassGraph wholeSky nowIndex={nowIndex} altitudes={altitudes} index={index} label={label} onChange={setIndex} />" : v.variant === "pass" ? "<AppPassGraph altitudes={altitudes} index={index} label={label} onChange={setIndex} />" : `${objectTimesReact(v)}\n<AppObjectGraph${attrs([["variant", v.variant, "visibility"], ["objectId", v.object, "high"], ["tone", v.tone, "deep-space"], ["horizon", v.horizon], ["state", v.graph, "data"]])}${v.graph === "failed" || v.graph === "moon-failed" ? " onRetry={retryGraph}" : ""} />`,
    flutter: (v) => v.variant === "path" ? "AstrPassGraph(wholeSky: true, nowIndex: nowIndex, altitudes: altitudes, index: index, labelForIndex: describeSample, onChanged: selectTime)" : v.variant === "pass" ? "AstrPassGraph(altitudes: altitudes, index: index, labelForIndex: describeSample, onChanged: selectTime)" : `${objectTimesFlutter(v)}\n${objectGraphFlutter(v)}`,
  },
  "cloud-cover-graph": {
    controls: [{ kind: "segment", key: "night", label: "Forecast", options: [{ value: "night", label: "Night" }, { value: "overcast", label: "Overcast" }, { value: "clear", label: "Clear" }] }],
    initial: { night: "night" },
    column: true,
    preview: (v) => <AppCloudCoverGraph data={v.night === "overcast" ? [80, 85, 90, 95, 92, 88, 90, 94, 96, 92, 90, 93, 95] : v.night === "clear" ? [3, 2, 0, 0, 1, 2, 4, 2, 1, 0, 0, 2, 5] : undefined} />,
    react: (v) => (v.night === "night" ? "<AppCloudCoverGraph />" : `<AppCloudCoverGraph data={[${v.night === "overcast" ? "80, 85, 90, 95, 92, 88, 90, 94, 96, 92, 90, 93, 95" : "3, 2, 0, 0, 1, 2, 4, 2, 1, 0, 0, 2, 5"}]} />`),
    flutter: (v) => `ConditionsGraph(\n  cloudCoverData: ${v.night === "night" ? "hourly" : v.night + "Hourly"},\n  startTime: start,\n  endTime: end,\n)\n// cloud layer only: no moonCurve, moonRiseTime or primeViewWindow`,
  },
};

function ControlRow({ control, value, onChange }: { control: Control; value: string | number | boolean; onChange: (v: string | number | boolean) => void }) {
  const id = useId();
  if (control.kind === "toggle")
    return (
      <div className="app-pg-row">
        <span>{control.label}</span>
        <div>
          <AppToggle label={control.label} hideLabel checked={Boolean(value)} onChange={onChange} />
        </div>
      </div>
    );
  if (control.kind === "range")
    return (
      <div className="app-pg-row">
        <label htmlFor={id}>{control.label}</label>
        <div className="app-pg-range">
          <input id={id} type="range" min={control.min} max={control.max} step={control.step ?? 1} value={Number(value)} onChange={(e) => onChange(Number(e.target.value))} />
          <output htmlFor={id}>{value}{control.unit}</output>
        </div>
      </div>
    );
  return (
    <div className="app-pg-row" role="group" aria-label={control.label}>
      <span>{control.label}</span>
      <div className="docs-chip-row">
        {control.options.map((o) => (
          <button key={o.value} type="button" className="app-ui app-button is-glass is-sm" aria-pressed={value === o.value} onClick={() => onChange(o.value)}>
            {o.label ?? pascal(o.value)}
          </button>
        ))}
      </div>
    </div>
  );
}

/** Pick a variant with the controls: the preview and both code blocks follow. */
export function Playground({ name }: { name: string }) {
  const config = CONFIGS[name] ?? COMPONENT_CONFIGS[name];
  if (!config) throw new Error(`No playground for ${name}`);
  const [values, setValues] = useState<Values>(config.initial);
  const [tab, setTab] = useState<"react" | "flutter">("react");
  const set = (key: string) => (v: string | number | boolean) => setValues((prev) => ({ ...prev, [key]: v }));
  return (
    <div className="app-pg">
      <div className="app-pg-controls">
        {config.controls.filter((c) => config.showControl?.(c.key, values) ?? true).map((c) => (
          <ControlRow key={c.key} control={c} value={values[c.key]} onChange={set(c.key)} />
        ))}
      </div>
      <AppStage column={config.column}>{config.preview(values)}</AppStage>
      <div className="docs-tablist" role="tablist" aria-label="Variant code">
        {(["react", "flutter"] as const).map((t) => (
          <button key={t} type="button" role="tab" className="docs-tab app-ui app-button is-glass is-sm" aria-selected={tab === t} onClick={() => setTab(t)}>
            {t === "react" ? "React" : "Flutter"}
          </button>
        ))}
      </div>
      {tab === "react" ? <CodeBlock lang="javascript" filename="Variant.tsx" code={config.react(values)} /> : <CodeBlock lang="dart" filename="variant.dart" code={config.flutter(values)} />}
    </div>
  );
}
