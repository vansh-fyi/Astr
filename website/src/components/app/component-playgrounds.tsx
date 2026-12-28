"use client";

import { Fragment, useCallback, useEffect, useState, type ReactNode } from "react";
import type { Config, Values } from "./playground";
import { AppButton, AppIconTile, Glyph, type GlyphName } from "./app-icons";
import { AppChoiceGroup, AppDisclosureRow, AppHitTarget, AppFocusRing, AppHourlyList, AppListRow, AppPill, AppPressable, AppRatingBars, AppReadout, AppReadoutGrid, AppScreen, AppScreenHeader, AppSectionHeader, AppSpinner, AppTheme, type AppHour, type ReadoutState, type RowVisibility, type SpinnerShape } from "./app-foundations";
import { AppDialog, AppSheet, AppStatus, AppToast, type StatusKind } from "./app-feedback";
import { AppGraphChrome } from "./app-graph-chrome";
import { AppConditionsGraph, AppLegend, type LegendKind } from "./app-graphs";
import { AppNightCalendarPreview } from "./app-night-calendar";
import { AppStartup } from "./app-widgets";
import { AppSkyCompassExample, AppSkyMapCanvas, AppSkyMapHeaderExample, AppSkyPathPanelExample } from "./app-sky-map";
import { AppGuidanceCardExample, GUIDANCE_CASES } from "./guidance-example";
import { AppEventList, AppEventRow, type EventGroup, type EventListState } from "./app-event";
import { AppForecastDayRow } from "./app-forecast-day-row";
import { AppScopeLineExample, AppSearchGroupExample, SCOPE_NOTES, SCOPE_WORDS, SEARCH_CASES } from "./search-example";
import { dartTone, TIME, TONE_LABEL, type PillTone, type Tone } from "./tokens";

const tones = Object.entries(TONE_LABEL).map(([value, label]) => ({ value, label }));
const options = (...values: string[]) => values.map((value) => ({ value, label: value[0].toUpperCase() + value.slice(1) }));
const tone = (v: Values) => v.tone as Tone;
const dt = (v: Values) => `AstrTone.${dartTone(tone(v))}`;
const toneControl = { kind: "segment" as const, key: "tone", label: "Tone", options: tones };
const dataStates = options("data", "loading", "stale", "unavailable");
/** The tones a pill may take, named by colour; deep space is the default look. */
const pillTones = (["deep-space", "aurora-green", "sodium-airglow", "oxygen-airglow"] as const).map((value) => ({ value, label: TONE_LABEL[value] }));
const readoutDetail = (v: Values) => v.state === "unavailable" ? "No position available" : v.state === "stale" ? "Updated 3 hours ago" : "Above the horizon";
/** The Visibility reading of the Atmospherics sheet: a Zone badge, the sky label, MPSAS and five rating bars (no meter). */
const visibilityDetail = (v: Values) => v.state === "unavailable" ? "No zone data" : v.state === "stale" ? "Updated 3 hours ago" : "21.30 MPSAS";
const statusTitles: Record<StatusKind, string> = { loading: "Loading forecast", empty: "No saved places", offline: "You are offline", unavailable: "Forecast unavailable", error: "Could not load forecast" };
const choices = [{ value: "planets", label: "Planets" }, { value: "stars", label: "Stars" }, { value: "clusters", label: "Clusters" }];
const hourRows = (now: boolean, tints = false): AppHour[] => [
  { time: "21:00", cloud: "12%", temperature: "8°", wind: "4 km/h", seeing: "Good", now, ...(tints ? { cloudTone: "aurora-green" as const, seeingTone: "aurora-green" as const } : {}) },
  { time: "22:00", cloud: "48%", temperature: "7°", wind: "5 km/h", seeing: "Fair", ...(tints ? { cloudTone: "sodium-airglow" as const, seeingTone: "sodium-airglow" as const } : {}) },
  ...(tints ? [{ time: "23:00", cloud: "86%", temperature: "6°", wind: "6 km/h", seeing: "Poor", cloudTone: "oxygen-airglow" as const, seeingTone: "oxygen-airglow" as const }] : []),
];

function ChoicePreview({ values }: { values: Values }) {
  const [selected, setSelected] = useState(String(values.selected));
  return <AppChoiceGroup choices={choices} selected={selected} onSelected={setSelected} scroll={Boolean(values.scroll)} tone={tone(values)} label="Object category" />;
}

function PressPreview({ values }: { values: Values }) {
  const [count, setCount] = useState(0);
  return <AppPressable tone={tone(values)} disabled={Boolean(values.disabled)} onClick={() => setCount((value) => value + 1)}>Pressed {count} times</AppPressable>;
}

/** The list-row playground's subtitle: a place name, or with Full subtitle a sentence long enough to need more than two lines. */
const rowTitle = (v: Values) => v.fullTitle ? "Perseids meteor shower, peak of the shower with the Moon below the horizon all night" : "London";
const rowSubtitle = (v: Values) => v.fullSubtitle ? "US AQI is a health index, shown for information only. The sky state uses haze (aerosols), which dims stars and scatters moonlight. At high sites the haze value can read too high." : "Saved observing place";

/**
 * Made-up values for the visibility slot: no object, place, weather or ephemeris is behind them. The preview and both code tabs
 * are built from this one table, so they cannot disagree. Clock times are the observer's local time.
 */
const ROW_VISIBILITY: Record<string, RowVisibility> = {
  excellent: { label: "Excellent", window: "from 21:40" },
  good: { label: "Good", window: "from 21:40" },
  fair: { label: "Fair", window: "until 04:02" },
  poor: { label: "Poor", window: "from 03:15" },
  "very-poor": { label: "Very poor", window: "until 05:10" },
  "not-visible": { label: "Not visible" },
  "too-cloudy": { label: "Too cloudy" },
  "no-clouds": { label: "Good", window: "from 21:40", note: "Clouds not included" },
  pending: { label: "Checking visibility", quiet: true },
  unavailable: { label: "Brightness unknown", quiet: true },
};
const visibilityOptions = [{ value: "off", label: "Off" }, { value: "excellent", label: "Excellent" }, { value: "good", label: "Good" }, { value: "fair", label: "Fair" }, { value: "poor", label: "Poor" }, { value: "very-poor", label: "Very poor" }, { value: "not-visible", label: "Not visible" }, { value: "too-cloudy", label: "Too cloudy" }, { value: "no-clouds", label: "Clouds not included" }, { value: "pending", label: "Pending" }, { value: "unavailable", label: "Unavailable" }];
const tagToneOptions = [{ value: "none", label: "None" }, ...pillTones];
/** The slot for the chosen tag, with the optional tone of its pill (a quiet slot ignores it). */
const visibilityOf = (v: Values): RowVisibility => ({ ...ROW_VISIBILITY[String(v.visibility)], ...(v.tagTone && v.tagTone !== "none" ? { tone: v.tagTone as PillTone } : {}) });
const visibilityReact = (v: Values) => {
  const slot = visibilityOf(v);
  const fields = [`label: ${JSON.stringify(slot.label)}`, slot.window && `window: ${JSON.stringify(slot.window)}`, slot.note && `note: ${JSON.stringify(slot.note)}`, slot.quiet && "quiet: true", slot.tone && `tone: ${JSON.stringify(slot.tone)}`].filter(Boolean).join(", ");
  const trailing = v.trail ? `\n  trailing={<><AppPill text="Mag 3.4" quiet /><Glyph name="chevron-right" /></>}` : "";
  return `// Made-up values, not a prediction.\n${sizedReact(`<AppListRow\n  title="Andromeda Galaxy"\n  subtitle="NGC 224 \u00b7 Galaxy"\n  visibility={{ ${fields} }}${trailing}\n  tone="${v.tone}"${v.disabled ? "\n  disabled" : ""}${v.pressable ? "\n  onClick={openObject}" : ""}\n/>`, v)}`;
};
const visibilityFlutter = (v: Values) => {
  const slot = visibilityOf(v);
  const fields = [dartString(slot.label), slot.window && `window: ${dartString(slot.window)}`, slot.note && `note: ${dartString(slot.note)}`, slot.quiet && "quiet: true", slot.tone && `tone: AstrTone.${dartTone(slot.tone)}`].filter(Boolean).join(", ");
  const trailing = v.trail ? "\n  trailing: const AstrPill('Mag 3.4', quiet: true),\n  trailingIcon: TablerIcons.chevronRight," : "";
  return `// Made-up values, not a prediction.\n${sizedDart(`AstrListRow(\n  title: 'Andromeda Galaxy',\n  subtitle: 'NGC 224 \u00b7 Galaxy',\n  visibility: const AstrRowVisibility(${fields}),${trailing}\n  tone: ${dt(v)},${v.disabled ? "\n  enabled: false," : ""}${v.pressable ? "\n  onPressed: openObject," : ""}\n)`, v)}`;
};

function RowPreview({ values }: { values: Values }) {
  const [selected, setSelected] = useState(Boolean(values.selected));
  if (values.visibility !== "off") return sized(<div className="app-ui app-disclosure">
    <p className="app-label-sm">Made-up values, not a prediction</p>
    <AppListRow title="Andromeda Galaxy" subtitle={"NGC 224 \u00b7 Galaxy"} visibility={visibilityOf(values)} trailing={values.trail ? <><AppPill text="Mag 3.4" quiet /><Glyph name="chevron-right" /></> : undefined} disabled={Boolean(values.disabled)} tone={tone(values)} onClick={values.pressable ? () => setSelected((current) => !current) : undefined} />
  </div>, values);
  return <AppListRow title={rowTitle(values)} subtitle={values.subtitle ? rowSubtitle(values) : undefined} subtitleMaxLines={values.fullSubtitle ? null : undefined} titleMaxLines={values.fullTitle ? null : undefined} glyph={values.icon ? "pin" : undefined} selected={selected} selectedLabel={values.selectedLabel ? "Selected" : undefined} disabled={Boolean(values.disabled)} tone={tone(values)} onClick={values.pressable ? () => setSelected((current) => !current) : undefined} />;
}

/**
 * Made-up pass values for the disclosure example: no orbit, place or prediction behind them. The preview and both code tabs
 * are built from this one object, so they cannot disagree. A null value reads --:--.
 */
type PassEvent = { label: string; value: string | null; direction?: string; heard?: string };
type PassSample = { when: string; facts: string; heard: string; events: PassEvent[]; name?: string; note?: string; noteHeard?: string };
const PASS_SAMPLES: Record<string, PassSample> = {
  qualified: {
    when: "Tue 22 Dec, 19:41",
    facts: "Maximum altitude 48° · SW to NE · Forecast cloud cover 20%",
    heard: "Maximum altitude 48 degrees, south-west to north-east, forecast cloud cover 20 percent",
    events: [
      { label: "Pass starts", value: "19:41", direction: "SW", heard: "south-west" },
      { label: "Peak", value: "19:44", direction: "SE", heard: "south-east" },
      { label: "Pass ends", value: "19:47", direction: "NE", heard: "north-east" },
    ],
  },
  // Sunlit for part of the pass only: the viewing times differ from the pass times.
  shadow: {
    when: "Wed 23 Dec, 17:58",
    facts: "Maximum altitude 63° · W to ESE · Forecast cloud cover 35%",
    heard: "Maximum altitude 63 degrees, west to east-south-east, forecast cloud cover 35 percent",
    events: [
      { label: "Pass starts", value: "17:58", direction: "W", heard: "west" },
      { label: "Peak", value: "18:01", direction: "SSW", heard: "south-south-west" },
      { label: "Pass ends", value: "18:05", direction: "ESE", heard: "east-south-east" },
      { label: "Viewing starts", value: "17:58", direction: "W", heard: "west" },
      { label: "Viewing ends", value: "18:02", direction: "SE", heard: "south-east" },
    ],
  },
  low: {
    when: "Thu 24 Dec, 05:12",
    facts: "Maximum altitude 7° · N to NE · Weather unknown · Very low",
    heard: "Maximum altitude 7 degrees, north to north-east, weather unknown, very low",
    events: [
      { label: "Pass starts", value: "05:12", direction: "N", heard: "north" },
      { label: "Peak", value: "05:14", direction: "NNE", heard: "north-north-east" },
      { label: "Pass ends", value: "05:16", direction: "NE", heard: "north-east" },
    ],
  },
  // The predictions begin inside the pass, so its start and the direction there are not known.
  clipped: {
    when: "Thu 24 Dec, --:--",
    facts: "Maximum altitude 31° · Ends NE · Forecast cloud cover 10%",
    heard: "Maximum altitude 31 degrees, ends north-east, forecast cloud cover 10 percent",
    events: [
      { label: "Pass starts", value: null },
      { label: "Peak", value: "19:02", direction: "SE", heard: "south-east" },
      { label: "Pass ends", value: "19:05", direction: "NE", heard: "north-east" },
    ],
    name: "Thu 24 Dec, peak 19:02",
    note: "In progress at window start",
    noteHeard: "In progress at window start, so the pass start time is not known",
  },
  unknown: {
    when: "Fri 25 Dec, 06:30",
    facts: "Maximum altitude 52° · SW to NE · Weather unknown · Visibility unknown",
    heard: "Maximum altitude 52 degrees, south-west to north-east, weather unknown, visibility unknown",
    events: [
      { label: "Pass starts", value: "06:30", direction: "SW", heard: "south-west" },
      { label: "Peak", value: "06:33", direction: "SE", heard: "south-east" },
      { label: "Pass ends", value: "06:36", direction: "NE", heard: "north-east" },
    ],
  },
};
const passSample = (v: Values) => PASS_SAMPLES[String(v.disclosure)];
const passDetailsName = (pass: PassSample) => `pass details for ${pass.name ?? pass.when}`;

/** The narrow column and the large text of the pass examples. */
const sized = (node: ReactNode, v: Values) => {
  const text = v.large ? <div className="app-large-text">{node}</div> : node;
  return v.narrow ? <div className="mx-auto w-full max-w-f233">{text}</div> : text;
};
const indent = (code: string) => code.replace(/\n/g, "\n  ");
const sizedReact = (code: string, v: Values) => {
  const text = v.large ? `<div className="app-large-text">\n  ${indent(code)}\n</div>` : code;
  return v.narrow ? `<div className="w-full max-w-f233">\n  ${indent(text)}\n</div>` : text;
};
const sizedDart = (code: string, v: Values) => {
  const text = v.large ? `MediaQuery(\n  data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(AstrLayout.phi)),\n  child: ${indent(code)},\n)` : code;
  return v.narrow ? `SizedBox(\n  width: AstrLayout.w233,\n  child: ${indent(text)},\n)` : text;
};

function PassRowPreview({ values }: { values: Values }) {
  const [expanded, setExpanded] = useState(Boolean(values.expanded));
  const pass = passSample(values);
  return sized(<div className="app-ui app-disclosure">
    <p className="app-label-sm">Made-up pass, not a prediction</p>
    <AppDisclosureRow title={pass.when} subtitle={pass.facts} spokenSubtitle={pass.heard} detailsName={passDetailsName(pass)} expanded={expanded} onExpandedChange={setExpanded} tone={tone(values)}
      details={<AppReadoutGrid>{pass.events.map((e) => <AppReadout key={e.label} label={e.label} value={e.value ?? undefined} detail={e.direction} spokenDetail={e.heard} state={e.value === null ? "unavailable" : "data"} placeholder="--:--" />)}</AppReadoutGrid>}
      note={pass.note && <AppPill text={pass.note} spoken={pass.noteHeard} quiet info />} />
  </div>, values);
}

const passReact = (v: Values) => {
  const pass = passSample(v);
  const cells = pass.events.map((e) => `\n    <AppReadout label="${e.label}"${e.value === null ? ' state="unavailable" placeholder="--:--"' : ` value="${e.value}"`}${e.direction ? ` detail="${e.direction}" spokenDetail="${e.heard}"` : ""} />`).join("");
  const note = pass.note ? `\n  note={<AppPill text="${pass.note}" spoken="${pass.noteHeard}" quiet info />}` : "";
  return `// Made-up values, not a prediction.\n${sizedReact(`<AppDisclosureRow\n  title="${pass.when}"\n  subtitle="${pass.facts}"\n  spokenSubtitle="${pass.heard}"\n  detailsName="${passDetailsName(pass)}"\n  expanded={expanded}\n  onExpandedChange={setExpanded}${v.tone !== "deep-space" ? `\n  tone="${v.tone}"` : ""}\n  details={<AppReadoutGrid>${cells}\n  </AppReadoutGrid>}${note}\n/>`, v)}`;
};
const passFlutter = (v: Values) => {
  const pass = passSample(v);
  const cells = pass.events.map((e) => `\n    AstrReadout(label: '${e.label}', ${e.value === null ? "state: AstrDataState.unavailable, placeholder: '--:--'" : `value: '${e.value}'`}${e.direction ? `, detail: '${e.direction}', spokenDetail: '${e.heard}'` : ""}, wrap: true),`).join("");
  const note = pass.note ? `\n  note: const AstrPill('${pass.note}', spoken: '${pass.noteHeard}', quiet: true, info: true),` : "";
  return `// Made-up values, not a prediction.\n${sizedDart(`AstrDisclosureRow(\n  title: '${pass.when}',\n  subtitle: '${pass.facts}',\n  spokenSubtitle: '${pass.heard}',\n  detailsName: '${passDetailsName(pass)}',\n  expanded: expanded,\n  onExpandedChanged: (bool value) => setState(() => expanded = value),${v.tone !== "deep-space" ? `\n  tone: ${dt(v)},` : ""}\n  details: const AstrReadoutGrid(children: <Widget>[${cells}\n  ]),${note}\n)`, v)}`;
};

/**
 * The pass readouts of the Readout page, made up like the row's passes. Each group has a heading, three cells and at most one
 * info pill, which says why cells read --:-- or what they wait for. Loading is the readout's own Loading variant.
 */
type PassCell = { label: string; value: string | null; detail?: string; heard?: string; detailHeard?: string };
type PassGroup = { title: string; cells: PassCell[]; loading?: boolean; note?: string; noteHeard?: string };
const NEXT = "Next likely visible pass";
const position = (cells: [string | null, string | null, string | null]): PassCell[] => [
  { label: "Altitude", value: cells[0], heard: cells[0] ? "48 degrees" : undefined },
  { label: "Azimuth", value: cells[1], heard: cells[1] ? "225 degrees" : undefined, detail: cells[1] ? "SW" : undefined, detailHeard: cells[1] ? "south-west" : undefined },
  { label: "Range", value: cells[2], heard: cells[2] ? "560 kilometres" : undefined },
];
const nextPass = (start: string | null, altitude: string | null, direction: [string, string] | null): PassCell[] => [
  { label: "Viewing starts", value: start },
  { label: "Maximum altitude", value: altitude, heard: altitude ? `${altitude.replace("°", "")} degrees` : undefined },
  { label: "Direction", value: direction?.[0] ?? null, heard: direction?.[1] },
];
const PASS_GROUPS: Record<string, PassGroup[]> = {
  position: [{ title: "Live position", cells: position(["48°", "225°", "560 km"]) }],
  next: [{ title: NEXT, cells: nextPass("19:41", "48°", ["SW", "south-west"]) }],
  mixed: [
    { title: NEXT, cells: nextPass(null, null, null), note: "Visibility could not be checked" },
    { title: "Live position", cells: position(["48°", "225°", "560 km"]) },
  ],
  clipped: [{ title: NEXT, cells: nextPass(null, "31°", null), note: "Viewing already in progress at window start", noteHeard: "Viewing already in progress at window start, so its start time and direction are not known" }],
  withheld: [{ title: "Live position", cells: position([null, null, null]), note: "Verified elevation needed", noteHeard: "ISS position and passes need verified ground elevation for this place" }],
  loading: [{ title: "Live position", cells: position([null, null, null]), loading: true, note: "Loading ISS data" }],
};
function PassReadoutsPreview({ values }: { values: Values }) {
  return sized(<div className="app-ui flex w-full flex-col gap-f8">
    <p className="app-label-sm">Made-up values, not a prediction</p>
    {PASS_GROUPS[String(values.pass)].map((group) => <Fragment key={group.title}>
      <AppSectionHeader label={group.title} />
      <AppReadoutGrid>{group.cells.map((c) => <AppReadout key={c.label} label={c.label} value={c.value ?? undefined} detail={c.detail} spokenValue={c.heard} spokenDetail={c.detailHeard} state={group.loading ? "loading" : c.value === null ? "unavailable" : "data"} placeholder="--:--" />)}</AppReadoutGrid>
      {group.note && <div className="app-times-note"><AppPill text={group.note} spoken={group.noteHeard} quiet info /></div>}
    </Fragment>)}
  </div>, values);
}
const passReadoutsReact = (v: Values) => `// Made-up values, not a prediction.\n${sizedReact(PASS_GROUPS[String(v.pass)].map((group) => {
  const cells = group.cells.map((c) => `\n  <AppReadout label="${c.label}"${group.loading ? ' state="loading"' : c.value === null ? ' state="unavailable" placeholder="--:--"' : ` value="${c.value}"`}${c.detail ? ` detail="${c.detail}" spokenDetail="${c.detailHeard}"` : ""}${c.heard && !group.loading ? ` spokenValue="${c.heard}"` : ""} />`).join("");
  const note = group.note ? `\n<AppPill text="${group.note}"${group.noteHeard ? ` spoken="${group.noteHeard}"` : ""} quiet info />` : "";
  return `<AppSectionHeader label="${group.title}" />\n<AppReadoutGrid>${cells}\n</AppReadoutGrid>${note}`;
}).join("\n"), v)}`;
const passReadoutsFlutter = (v: Values) => `// Made-up values, not a prediction.\n${sizedDart(`Column(\n  crossAxisAlignment: CrossAxisAlignment.stretch,\n  spacing: AstrSpace.f8,\n  children: const <Widget>[${PASS_GROUPS[String(v.pass)].map((group) => {
  const cells = group.cells.map((c) => `\n      AstrReadout(label: '${c.label}', ${group.loading ? "state: AstrDataState.loading" : c.value === null ? "state: AstrDataState.unavailable, placeholder: '--:--'" : `value: '${c.value}'`}${c.detail ? `, detail: '${c.detail}', spokenDetail: '${c.detailHeard}'` : ""}${c.heard && !group.loading ? `, spokenValue: '${c.heard}'` : ""}, wrap: true),`).join("");
  const note = group.note ? `\n    Center(child: AstrPill('${group.note}'${group.noteHeard ? `, spoken: '${group.noteHeard}'` : ""}, quiet: true, info: true)),` : "";
  return `\n    AstrSectionHeader('${group.title}'),\n    AstrReadoutGrid(children: <Widget>[${cells}\n    ]),${note}`;
}).join("")}\n  ],\n)`, v)}`;

function ScreenPreview({ values }: { values: Values }) {
  const [back, setBack] = useState(false);
  return <AppScreen header={<AppScreenHeader title="Objects" subtitle={values.subtitle ? "Tonight's sky" : undefined} onBack={values.back ? () => setBack(true) : undefined} />}><AppSectionHeader label="Planets" /><AppListRow title="Jupiter" subtitle="Example catalogue row" glyph="planet" />{back && <p className="app-label-md" role="status">Back requested</p>}</AppScreen>;
}

const startupSteps = [{ value: "sky", label: "Loading sky data" }, { value: "location", label: "Finding your location" }, { value: "other", label: "Preparing Astr" }];
const startupStatus = (v: Values) => startupSteps.find((step) => step.value === v.step)?.label ?? "Preparing Astr";
const startupFailure = (v: Values) => v.long ? "Astr couldn’t start because the sky data on this device could not be opened. Try again." : "Astr couldn’t start. Try again.";

function StartupPreview({ values }: { values: Values }) {
  const [retried, setRetried] = useState(false);
  const [run, setRun] = useState(0);
  const [leaving, setLeaving] = useState(false);
  const [finished, setFinished] = useState(false);
  const failed = values.state === "error" && !retried;
  const startLeaving = useCallback(() => setLeaving(true), []);
  const finish = useCallback(() => setFinished(true), []);
  const replay = () => { setRetried(false); setLeaving(false); setFinished(false); setRun((count) => count + 1); };
  // The hand-off: Home sits under the startup; when the exit starts, the Dialog scrim and the logo loader fade in over it.
  return <div className="app-startup-demo">
    <div className={`app-startup-frame${values.short ? " is-short" : ""}`}>
      <div className="app-ui app-handoff">
        <div className="app-handoff-home app-screen"><div className="app-screen-body"><p className="app-label-md" role="status">Home appears here.</p></div></div>
        {leaving && <div className="app-handoff-loading"><AppSpinner shape="logo" still={Boolean(values.still)} /></div>}
        {!finished && <AppStartup key={run} still={Boolean(values.still)} ready={Boolean(values.ready)} onLeaving={startLeaving} onFinished={finish}
          status={values.state === "loading" || retried ? startupStatus(values) : undefined}
          failure={failed ? startupFailure(values) : undefined}
          onRetry={failed && values.retry ? () => setRetried(true) : undefined} />}
      </div>
    </div>
    <AppButton variant="glass" size="sm" onClick={replay}>Replay</AppButton>
  </div>;
}

const toastMessage = (v: Values) => v.kind === "error"
  ? v.long ? "This place could not be saved because the device storage is full. Free some space and try again." : "Place could not be saved"
  : v.long ? "Saved place beside the northern mountain ridge renamed to Dark-sky field" : "Place saved";

function FeedbackPreview({ name, values }: { name: string; values: Values }) {
  const [open, setOpen] = useState(false);
  const [result, setResult] = useState<string>();
  const close = useCallback(() => setOpen(false), []);
  return <div className="app-screen">
    <AppButton variant="glass" onClick={() => setOpen(true)}>{name === "toast" ? "Show toast" : name === "sheet" ? "Open sheet" : values.usage === "gps" ? "Show GPS guidance" : values.usage === "recovery" ? "Show location recovery" : "Delete place"}</AppButton>
    {result && <p className="app-label-md" role="status">{result}</p>}
    {name === "toast" && open && <AppToast message={toastMessage(values)} kind={values.kind as "info" | "error"} duration={Number(values.duration) * 1000} onDismiss={close} />}
    {name === "sheet" && <AppSheet open={open} title="Choose a place" subtitle={values.subtitle ? "Saved observing locations" : undefined} expand={Boolean(values.expand)} snap={values.snap as "minor" | "major" | "tall"} onClose={close}
      trailing={values.trailing ? <button type="button" className="app-ui app-button is-glass is-sm" onClick={() => setResult("Refresh requested")}>Refresh</button> : undefined}
      footer={values.footer ? <><AppButton variant="glass" onClick={close}>Cancel</AppButton><AppButton onClick={close}>Done</AppButton></> : undefined}>
      {Array.from({ length: Number(values.rows) }, (_, index) => <AppListRow key={index} title={index === 0 ? "Current location" : `Saved place ${index}`} subtitle="Example location" glyph="pin" onClick={() => { setResult(`Selected place ${index + 1}`); close(); }} />)}
    </AppSheet>}
    {name === "dialog" && <AppDialog open={open}
      title={values.usage === "gps" ? "Location services are off" : values.usage === "recovery" ? "Couldn’t find your location" : "Delete this place?"}
      message={values.usage === "gps" ? "Turn on location services in your device settings to use your current location. You can also choose a place manually." : values.usage === "recovery" ? "Choose a place manually or try again." : "This removes the saved place from this device."}
      confirmLabel={values.usage === "gps" ? "Understood" : values.usage === "recovery" ? "Choose location" : "Delete"}
      cancelLabel={values.usage === "gps" ? "Ignore" : values.usage === "recovery" ? "Try again" : values.cancelLabel === "keep" ? "Keep place" : "Cancel"}
      confirmTone={values.usage === "delete" ? tone(values) : "deep-space"}
      stackActions={values.usage === "recovery"} dismissible={values.usage !== "recovery"}
      onActionResult={(action) => { setResult(action === "primary" ? "Primary action" : action === "secondary" ? "Secondary action" : "Dismissed"); close(); }} />}
  </div>;
}

/**
 * A pressed example Retry is the spinner alone for TIME.f144 (a stand-in for the action, not a motion step), then the
 * status returns so it can be pressed again.
 */
function StatusPreview({ values }: { values: Values }) {
  const [retrying, setRetrying] = useState(false);
  useEffect(() => {
    if (!retrying) return;
    const reply = window.setTimeout(() => setRetrying(false), TIME.f144);
    return () => window.clearTimeout(reply);
  }, [retrying]);
  const kind = values.kind as StatusKind;
  return <AppStatus kind={kind} title={statusTitles[kind]} detail={values.detail ? "Try again when a connection is available." : undefined} actionLabel={values.action ? "Retry" : undefined} actionBusy={retrying} onAction={values.action ? () => setRetrying(true) : undefined} />;
}

/** The Forecast cases of the Status playground: which night's Moon phase is missing and why. */
const forecastNote = (v: Values) => v.scenario === "forecast-unsupported"
  ? { text: "Date not supported", spoken: "Moon phase not supported for this date" }
  : { text: "Moon phase unavailable", spoken: undefined };

/**
 * Forecast nights beside a local Moon phase status. The rated night keeps its rating. The night whose Moon phase is
 * missing keeps its date and covered cloud, shows `--%` in the Moon's place and one quiet info pill at the row's end,
 * never a status block. An unsupported date has no Retry. A recoverable calculation failure also shows the list's one
 * shared status with Retry above the nights; pressed, that status is the spinner alone for TIME.f144 (a stand-in for
 * the action), then returns.
 */
function ForecastStatusPreview({ values }: { values: Values }) {
  const [retrying, setRetrying] = useState(false);
  useEffect(() => {
    if (!retrying) return;
    const reply = window.setTimeout(() => setRetrying(false), TIME.f144);
    return () => window.clearTimeout(reply);
  }, [retrying]);
  const note = forecastNote(values);
  return <>
    {values.scenario === "forecast-recoverable" && <AppStatus kind="error" title={note.text} actionLabel="Retry" onAction={() => setRetrying(true)} actionBusy={retrying} />}
    <AppListRow title="Today" subtitle="Jun 30 · Cloud 20% · Moon 25% lit" trailing={<span className="app-label-md">GOOD</span>} />
    <AppListRow title="Thursday" subtitle="Jul 1 · Cloud 20% · Moon --% lit" trailing={<AppPill text={note.text} spoken={note.spoken} quiet info />} />
  </>;
}

/** A Dart string literal: single quotes, with any apostrophe escaped. */
const headerLine = (v: Values) => v.state === "night" ? "27 Dec \u00b7 18:12\u201305:40" : v.state === "moment" ? "27 Dec \u00b7 23:50" : "Dehradun, India";
const dartString = (text: string) => `'${text.replace(/'/g, "\\'")}'`;
const jsString = (text: string) => JSON.stringify(text);
const searchCase = (v: Values) => SEARCH_CASES[String(v.status)] ?? SEARCH_CASES.none;
/** The words a status case draws: the long partial answer, the offline words beside saved rows, or the case's own. */
const searchWords = (v: Values) => {
  const c = searchCase(v);
  return v.long && c.status === "partial" ? "Partial results \u00b7 JPL and the name index did not answer in time" : v.rows && c.withRows ? c.withRows : c.text;
};
const searchSpoken = (v: Values) => {
  const c = searchCase(v);
  return v.rows && c.withRows ? "Offline. Online results are not available" : c.spoken;
};
const searchReact = (v: Values) => {
  const c = searchCase(v);
  const words = searchWords(v);
  const spoken = searchSpoken(v);
  const lines = [`label=${jsString(v.long ? "Small bodies and the comet fragments that share a designation" : c.family)}`, `rows={${v.rows ? "rows" : "[]"}}`];
  if (c.status !== "none") lines.push(`status="${c.status}"`);
  if (words) lines.push(`statusText=${jsString(words)}`);
  if (spoken && spoken !== words) lines.push(`spokenStatus=${jsString(spoken)}`);
  if (c.retry) lines.push("onRetry={retryJpl}", `retryLabel=${jsString(c.retryLabel ?? "Retry")}`, "retryBusy={retrying}", `busyText=${jsString(c.busyText ?? "Searching")}`);
  return sizedReact(`<AppSearchGroup\n  ${lines.join("\n  ")}\n/>`, v);
};
const searchFlutter = (v: Values) => {
  const c = searchCase(v);
  const words = searchWords(v);
  const spoken = searchSpoken(v);
  const lines = [`label: ${dartString(v.long ? "Small bodies and the comet fragments that share a designation" : c.family)},`, `rows: ${v.rows ? "rows" : "const <Widget>[]"},`];
  if (c.status !== "none") lines.push(`status: AstrSearchGroupStatus.${c.status},`);
  if (words) lines.push(`statusText: ${dartString(words)},`);
  if (spoken && spoken !== words) lines.push(`spokenStatus: ${dartString(spoken)},`);
  if (c.retry) lines.push("onRetry: retryJpl,", `retryLabel: ${dartString(c.retryLabel ?? "Retry")},`, "retryBusy: retrying,", `busyText: ${dartString(c.busyText ?? "Searching")},`);
  return sizedDart(`AstrSearchGroup(\n  ${lines.join("\n  ")}\n)`, v);
};
const scopeNote = (v: Values) => SCOPE_NOTES[String(v.note)];
const guidanceCase = (v: Values) => GUIDANCE_CASES[String(v.state)] ?? GUIDANCE_CASES["visible-now"];
/** The card's state names, as the enum spells them in Dart and the union in React. */
const guidanceReact = (v: Values) => {
  const c = guidanceCase(v);
  const lines = [`state="${c.state}"`];
  if (c.mark) lines.push(`mark="${c.mark}"`);
  if (c.verdict) lines.push(`verdict=${jsString(c.verdict)}`);
  if (c.reason) lines.push(`reason=${jsString(c.reason)}`);
  if (c.note) lines.push(`note=${jsString(c.note)}`);
  if (c.spokenNote) lines.push(`spokenNote=${jsString(c.spokenNote)}`);
  if (c.retry) lines.push("onRetry={retryGuidance}", `retryLabel=${jsString(c.retryLabel ?? "Retry")}`, "retryBusy={retrying}", `busyText=${jsString(c.busyText ?? "Loading guidance")}`);
  return `// Made-up values, not a prediction.\n${sizedReact(`<AppGuidanceCard\n  ${lines.join("\n  ")}\n/>`, v)}`;
};
const guidanceFlutter = (v: Values) => {
  const c = guidanceCase(v);
  const lines = [`state: AstrGuidanceState.${c.state},`];
  if (c.mark) lines.push(`mark: AstrGuidanceMark.${c.mark},`);
  if (c.verdict) lines.push(`verdict: ${dartString(c.verdict)},`);
  if (c.reason) lines.push(`reason: ${dartString(c.reason)},`);
  if (c.note) lines.push(`note: ${dartString(c.note)},`);
  if (c.spokenNote) lines.push(`spokenNote: ${dartString(c.spokenNote)},`);
  if (c.retry) lines.push("onRetry: retryGuidance,", `retryLabel: ${dartString(c.retryLabel ?? "Retry")},`, "retryBusy: retrying,", `busyText: ${dartString(c.busyText ?? "Loading guidance")},`);
  return `// Made-up values, not a prediction.\n${sizedDart(`AstrGuidanceCard(\n  ${lines.join("\n  ")}\n)`, v)}`;
};

/**
 * Made-up events for the Event row page: no ephemeris, place or forecast is behind them, and the glyphs are examples (which
 * glyph an event type takes is the screen's choice). The preview and both code tabs are built from this one table. The tag
 * tones are the ones the app reads from its Objects verdict mapping; the row never decides a tone. Times are 24-hour.
 */
type EventCase = { name: string; glyph: GlyphName; dartGlyph: string; time?: string; visibility?: RowVisibility };
const EVENT_NAMES = { short: "Moon and Jupiter conjunction", long: "Moon and Venus close approach, low in the south-west with the Moon below the horizon for most of the night" };
const EVENT_CASES: Record<string, EventCase> = {
  informational: { name: "March equinox", glyph: "calendar", dartGlyph: "TablerIcons.calendar", time: "16:01" },
  rateable: { name: EVENT_NAMES.short, glyph: "moon", dartGlyph: "TablerIcons.moon", visibility: { label: "Good", window: "from 21:40", tone: "deep-space" } },
  pending: { name: EVENT_NAMES.short, glyph: "moon", dartGlyph: "TablerIcons.moon", visibility: { label: "Checking visibility", quiet: true } },
  "no-clouds": { name: EVENT_NAMES.short, glyph: "moon", dartGlyph: "TablerIcons.moon", visibility: { label: "Good", window: "from 21:40", note: "Clouds not included", tone: "deep-space" } },
  "too-cloudy": { name: "Mars opposition", glyph: "planet", dartGlyph: "TablerIcons.planet", visibility: { label: "Too cloudy" } },
};
const eventCase = (v: Values): EventCase => {
  const base = EVENT_CASES[String(v.state)] ?? EVENT_CASES.informational;
  return v.longName ? { ...base, name: EVENT_NAMES.long } : base;
};
const eventMap = (v: Values) => v.map !== false;
function EventPreview({ values }: { values: Values }) {
  const c = eventCase(values);
  return sized(<div className="app-ui app-disclosure">
    <p className="app-label-sm">Made-up event, not a prediction</p>
    <AppEventRow name={c.name} glyph={c.glyph} {...(c.visibility ? { visibility: c.visibility } : { time: c.time })} hasMap={eventMap(values)} />
  </div>, values);
}
/** The one row, as React and as Flutter, from the one table: the Event row page and the Event list page both read these. */
const eventRowReact = (c: EventCase, map: boolean) => {
  const fields = c.visibility ? [`label: ${jsString(c.visibility.label)}`, c.visibility.window && `window: ${jsString(c.visibility.window)}`, c.visibility.note && `note: ${jsString(c.visibility.note)}`, c.visibility.quiet && "quiet: true", c.visibility.tone && `tone: ${jsString(c.visibility.tone)}`].filter(Boolean).join(", ") : "";
  const lines = [`name=${jsString(c.name)}`, `glyph="${c.glyph}"`];
  if (c.visibility) lines.push(`visibility={{ ${fields} }}`);
  else if (c.time) lines.push(`time=${jsString(c.time)}`);
  if (map) lines.push("hasMap", "onMap={showOnSkyMap}");
  return `<AppEventRow\n  ${lines.join("\n  ")}\n/>`;
};
const eventRowDart = (c: EventCase, map: boolean) => {
  const fields = c.visibility ? [dartString(c.visibility.label), c.visibility.window && `window: ${dartString(c.visibility.window)}`, c.visibility.note && `note: ${dartString(c.visibility.note)}`, c.visibility.quiet && "quiet: true", c.visibility.tone && `tone: AstrTone.${dartTone(c.visibility.tone)}`].filter(Boolean).join(", ") : "";
  const lines = [`name: ${dartString(c.name)},`, `glyph: ${c.dartGlyph},`];
  if (c.visibility) lines.push(`visibility: const AstrRowVisibility(${fields}),`);
  else if (c.time) lines.push(`time: ${dartString(c.time)},`);
  if (map) lines.push("onShowOnMap: showOnSkyMap,");
  return `AstrEventRow(\n  ${lines.join("\n  ")}\n)`;
};
const eventReact = (v: Values) => `// Made-up values, not a prediction.\n${sizedReact(eventRowReact(eventCase(v), eventMap(v)), v)}`;
const eventFlutter = (v: Values) => `// Made-up values, not a prediction.\n${sizedDart(eventRowDart(eventCase(v), eventMap(v)), v)}`;

/**
 * Made-up events and dates for the Event list page. Nothing observed is behind them: no ephemeris, place or forecast. The preview and
 * both code tabs are built from this one table. Dates on is the Forecast's Upcoming events (a date column per group); dates off is
 * Home's flat Events of today. Which words a state takes is on the page; the failure and unsupported words are the component's own.
 */
type ListEvent = EventCase & { map: boolean };
type ListGroupCase = { label?: string; weekday?: string; day?: string; month?: string; events: ListEvent[]; note?: string; unsupported?: boolean };
type ListCase = { state: EventListState; title: string; caption?: string; groups: ListGroupCase[] };
const NO_NIGHT_HOME = "The sky does not get dark enough tonight";
const NO_NIGHT_DATE = "The sky does not get dark enough";
const listEvents = (noWeather: boolean) => {
  const note = noWeather ? "Clouds not included" : undefined;
  return {
    conjunction: { ...EVENT_CASES.rateable, visibility: { label: "Good", window: "from 21:40", note, tone: "deep-space" as const }, map: true },
    opposition: { name: "Mars opposition", glyph: "planet" as const, dartGlyph: "TablerIcons.planet", visibility: { label: "Good", window: "from 20:10", note, tone: "deep-space" as const }, map: true },
    fullMoon: { name: "Full Moon", glyph: "moon" as const, dartGlyph: "TablerIcons.moon", time: "03:08", map: true },
    lastQuarter: { name: "Last quarter Moon", glyph: "moon" as const, dartGlyph: "TablerIcons.moon", time: "09:05", map: true },
  };
};
const withoutVerdict = (e: ListEvent): ListEvent => ({ name: e.name, glyph: e.glyph, dartGlyph: e.dartGlyph, time: e.time, map: e.map });
const listCase = (v: Values): ListCase => {
  const dates = v.dates !== false;
  const e = listEvents(Boolean(v.noWeather));
  const state = String(v.state);
  const title = dates ? "Upcoming events" : "Events of today";
  const empty = dates ? "No events in these seven nights" : "No events tonight";
  const g1 = { label: "Thursday 14 January", weekday: "Thu", day: "14", month: "Jan" };
  const g2 = { label: "Friday 15 January", weekday: "Fri", day: "15", month: "Jan" };
  const g3 = { label: "Saturday 16 January", weekday: "Sat", day: "16", month: "Jan" };
  if (state === "loading") return { state: "loading", title, groups: [] };
  if (state === "empty") return { state: "empty", title, caption: empty, groups: [] };
  if (state === "failure") return { state: "failure", title, groups: [] };
  if (state === "unsupported" && !dates) return { state: "unsupported", title, groups: [] };
  if (!dates) {
    const flat = [e.fullMoon, e.conjunction, e.opposition];
    return state === "no-night"
      ? { state: "noNight", title, caption: NO_NIGHT_HOME, groups: [{ events: [e.fullMoon, withoutVerdict(e.conjunction)] }] }
      : { state: "events", title, groups: [{ events: flat }] };
  }
  return {
    state: "events", title,
    groups: [
      { ...g1, events: [e.conjunction, e.fullMoon] },
      state === "unsupported" ? { ...g2, events: [], unsupported: true }
        : state === "no-night" ? { ...g2, events: [withoutVerdict(e.opposition)], note: NO_NIGHT_DATE }
        : { ...g2, events: [e.opposition] },
      { ...g3, events: [e.lastQuarter] },
    ],
  };
};
const listGroups = (c: ListCase): EventGroup[] => c.groups.map((g) => ({
  label: g.label, weekday: g.weekday, day: g.day, month: g.month, note: g.note, unsupported: g.unsupported,
  rows: g.events.map((r, i) => <AppEventRow key={i} name={r.name} glyph={r.glyph} {...(r.visibility ? { visibility: r.visibility } : { time: r.time })} hasMap={r.map} />),
}));
const tail = (code: string, pad: string) => code.replace(/\n/g, `\n${pad}`);
const listReact = (v: Values) => {
  const c = listCase(v);
  const lines = [`title=${jsString(c.title)}`, `state="${c.state}"`];
  if (c.caption) lines.push(`caption=${jsString(c.caption)}`);
  if (c.state === "failure" && v.retry !== false) lines.push("onRetry={reloadEvents}");
  if (c.groups.length) {
    const groups = c.groups.map((g) => {
      const head = [g.label !== undefined && `label: ${jsString(g.label)}, weekday: ${jsString(g.weekday ?? "")}, day: ${jsString(g.day ?? "")}, month: ${jsString(g.month ?? "")},`, g.note !== undefined && `note: ${jsString(g.note)},`, g.unsupported && "unsupported: true,"].filter(Boolean);
      const rows = g.events.length ? [`rows: [\n${g.events.map((r) => `    ${tail(eventRowReact(r, r.map), "    ")},`).join("\n")}\n  ],`] : [];
      return `  {\n    ${[...head, ...rows].join("\n    ")}\n  },`;
    }).join("\n");
    lines.push(`groups={[\n${tail(groups, "  ")}\n]}`);
  }
  return `// Made-up values, not a prediction.\n${sizedReact(`<AppEventList\n  ${tail(lines.join("\n"), "  ")}\n/>`, v)}`;
};
const listFlutter = (v: Values) => {
  const c = listCase(v);
  const lines = [`title: ${dartString(c.title)},`, `state: AstrEventListState.${c.state},`];
  if (c.caption) lines.push(`caption: ${dartString(c.caption)},`);
  if (c.state === "failure" && v.retry !== false) lines.push("onRetry: reloadEvents,");
  if (c.groups.length) {
    const groups = c.groups.map((g) => {
      const head = [g.label !== undefined && `label: ${dartString(g.label)}, weekday: ${dartString(g.weekday ?? "")}, day: ${dartString(g.day ?? "")}, month: ${dartString(g.month ?? "")},`, g.note !== undefined && `note: ${dartString(g.note)},`, g.unsupported && "unsupported: true,"].filter(Boolean);
      const rows = g.events.length ? [`rows: <Widget>[\n${g.events.map((r) => `    ${tail(eventRowDart(r, r.map), "    ")},`).join("\n")}\n  ],`] : [];
      return `  AstrEventGroup(\n    ${[...head, ...rows].join("\n    ")}\n  ),`;
    }).join("\n");
    lines.push(`groups: <AstrEventGroup>[\n${groups}\n],`);
  }
  return `// Made-up values, not a prediction.\n${sizedDart(`AstrEventList(\n  ${tail(lines.join("\n"), "  ")}\n)`, v)}`;
};
function EventListPreview({ values }: { values: Values }) {
  const c = listCase(values);
  return sized(<div className="app-ui app-disclosure">
    <p className="app-label-sm">Made-up events, not a prediction</p>
    <AppEventList title={c.title} state={c.state} caption={c.caption} groups={listGroups(c)} onRetry={c.state === "failure" && values.retry !== false ? () => undefined : undefined} />
  </div>, values);
}

/**
 * Made-up nights for the Forecast day row page. No ephemeris, forecast or place is behind them. The state and cause words are Home's sky hero
 * words (HomeSkyHero.stateLabel and causeLabel) and the pills are its limit words (limitLabel), so the page invents none. The preview and
 * both code tabs are built from this one table. A night with weather coverage is pressable; every other state is a static row.
 */
type ForecastCase = { title: string; date: string; state?: string; cause?: string; cloud?: string; note?: string; loading?: boolean; press: boolean };
const FORECAST_CASES: Record<string, ForecastCase> = {
  covered: { title: "Tuesday", date: "29 Dec", state: "Starry skies", cause: "Limited by cloud", cloud: "Cloud 32%", press: true },
  beyond: { title: "Saturday", date: "9 Jan", state: "Starry skies", cause: "Nothing significant limits the sky", note: "Weather unavailable", press: false },
  failed: { title: "Friday", date: "1 Jan", state: "Few stars", cause: "Limited by the moon", note: "Weather unavailable for this time", press: false },
  unsupported: { title: "Monday", date: "28 Dec 2027", note: "Date not supported", press: false },
  "no-night": { title: "Sunday", date: "21 Jun", state: "The sky does not get dark enough", note: "Weather unavailable", press: false },
  loading: { title: "Wednesday", date: "30 Dec", loading: true, press: false },
};
const forecastCase = (v: Values): ForecastCase => {
  const base = FORECAST_CASES[String(v.state)] ?? FORECAST_CASES.covered;
  if (!v.longText || base.loading) return base;
  return { ...base, title: "Wednesday", ...(base.state === "Starry skies" || base.state === "Few stars" ? { state: "Milky Way visible", cause: "Limited by light pollution" } : {}) };
};
function ForecastPreview({ values }: { values: Values }) {
  const c = forecastCase(values);
  return sized(<div className="app-ui app-disclosure">
    <p className="app-label-sm">Made-up night, not a prediction</p>
    <AppForecastDayRow title={c.title} date={c.date} state={c.state} cause={c.cause} cloud={c.cloud} note={c.note} loading={c.loading} selected={Boolean(values.selected)} onClick={c.press ? () => undefined : undefined} />
  </div>, values);
}
const forecastReact = (v: Values) => {
  const c = forecastCase(v);
  const lines = [`title=${jsString(c.title)}`, `date=${jsString(c.date)}`];
  if (c.state) lines.push(`state=${jsString(c.state)}`);
  if (c.cause) lines.push(`cause=${jsString(c.cause)}`);
  if (c.cloud) lines.push(`cloud=${jsString(c.cloud)}`);
  if (c.note) lines.push(`note=${jsString(c.note)}`);
  if (c.loading) lines.push("loading");
  if (v.selected) lines.push("selected");
  if (c.press) lines.push("onClick={selectNight}");
  return `// Made-up values, not a prediction.\n${sizedReact(`<AppForecastDayRow\n  ${lines.join("\n  ")}\n/>`, v)}`;
};
const forecastFlutter = (v: Values) => {
  const c = forecastCase(v);
  const lines = [`title: ${dartString(c.title)},`, `date: ${dartString(c.date)},`];
  if (c.state) lines.push(`state: ${dartString(c.state)},`);
  if (c.cause) lines.push(`cause: ${dartString(c.cause)},`);
  if (c.cloud) lines.push(`cloud: ${dartString(c.cloud)},`);
  if (c.note) lines.push(`note: ${dartString(c.note)},`);
  if (c.loading) lines.push("loading: true,");
  if (v.selected) lines.push("selected: true,");
  if (c.press) lines.push("onPressed: selectNight,");
  return `// Made-up values, not a prediction.\n${sizedDart(`AstrForecastDayRow(\n  ${lines.join("\n  ")}\n)`, v)}`;
};

const legendItems: { label: string; kind: LegendKind }[] = [
  { label: "Cloud", kind: "cloud" }, { label: "Moon", kind: "moon" }, { label: "Prime view", kind: "prime" }, { label: "Now", kind: "now" }, { label: "Moon rise", kind: "rise" }, { label: "Object", kind: "object" },
];

export const COMPONENT_CONFIGS: Record<string, Config> = {
  "night-calendar": {
    controls: [],
    initial: {},
    preview: () => <AppNightCalendarPreview />,
    react: () => "<AppNightCalendarPreview />",
    flutter: () => "AstrCalendar(\n  selected: selected,\n  today: today,\n  first: first,\n  last: last,\n  previousIcon: TablerIcons.chevronLeft,\n  nextIcon: TablerIcons.chevronRight,\n  onSelect: selectDay,\n)",
  },
  theme: {
    controls: [{ kind: "toggle", key: "body", label: "Body text" }], initial: { body: true }, column: true,
    preview: (v) => <AppTheme><div className="app-screen-body"><span className="app-title">Astr at night</span>{v.body && <p className="app-body">Dark ground, shared text and colour roles.</p>}</div></AppTheme>,
    react: (v) => `<AppTheme><div className="app-screen-body"><span className="app-title">Astr at night</span>${v.body ? '<p className="app-body">Dark ground, shared text and colour roles.</p>' : ""}</div></AppTheme>`,
    flutter: () => "MaterialApp(theme: AstrTheme.dark, darkTheme: AstrTheme.dark, themeMode: ThemeMode.dark)",
  },
  pressable: {
    controls: [toneControl, { kind: "toggle", key: "disabled", label: "Disabled" }], initial: { tone: "deep-space", disabled: false },
    preview: (v) => <PressPreview values={v} />,
    react: (v) => `<AppPressable tone="${v.tone}" disabled={${v.disabled}} onClick={activate}>Activate</AppPressable>`,
    flutter: (v) => `AstrPressable(enabled: ${!v.disabled}, onPressed: activate, builder: (context, state) => drawControl(state))\n// state: hovered, focused, pressed, enabled, still`,
  },
  "focus-and-hit-targets": {
    controls: [{ kind: "toggle", key: "visible", label: "Focus ring" }], initial: { visible: true },
    preview: (v) => <AppHitTarget><AppFocusRing visible={Boolean(v.visible)}><AppIconTile glyph="compass" size="sm" label="Explore" /></AppFocusRing></AppHitTarget>,
    react: (v) => `<AppHitTarget><AppFocusRing visible={${v.visible}}><AppIconTile glyph="compass" size="sm" label="Explore" /></AppFocusRing></AppHitTarget>`,
    flutter: (v) => `AstrFocusRing(visible: ${v.visible}, color: AstrRoles.accent, radius: BorderRadius.circular(AstrRadius.f13), child: AstrHitTarget(onPressed: explore, child: AstrGlassTile(size: AstrTileSize.sm, icon: TablerIcons.compass, label: 'Explore', onPressed: explore)))`,
  },
  spinner: {
    controls: [{ kind: "segment", key: "shape", label: "Shape", options: [{ value: "ring", label: "Ring" }, { value: "logo", label: "Logo" }] }, { kind: "toggle", key: "still", label: "Still preview" }], initial: { shape: "ring", still: false },
    preview: (v) => <AppSpinner shape={v.shape as SpinnerShape} still={Boolean(v.still)} />,
    react: (v) => `<AppSpinner${v.shape === "logo" ? ' shape="logo"' : ""} still={${v.still}} />`,
    flutter: (v) => `const AstrSpinner(${v.shape === "logo" ? "\n  shape: AstrSpinnerShape.logo,\n  logo: AssetImage('assets/icons/astr/astr-mark.png'),\n" : ""})\n// Reduced motion follows MediaQuery.disableAnimations: the mark stands still.`,
  },
  pill: {
    controls: [{ kind: "toggle", key: "quiet", label: "Quiet" }, { kind: "toggle", key: "compact", label: "Compact (readout head)" }, { kind: "toggle", key: "info", label: "Info" }, { kind: "segment", key: "text", label: "Label", options: [{ value: "zone", label: "Zone" }, { value: "pinned", label: "Pinned" }, { value: "note", label: "Statement" }, { value: "aqi", label: "US AQI 42" }] }, { kind: "segment", key: "tone", label: "Tone", options: pillTones }], initial: { quiet: false, compact: false, info: false, text: "zone", tone: "deep-space" },
    preview: (v) => <AppPill text={pillText(v)} spoken={pillSpoken(v)} tone={pillTone(v)} quiet={Boolean(v.quiet)} compact={Boolean(v.compact)} info={Boolean(v.info)} />,
    react: (v) => `<AppPill text="${pillText(v)}"${pillSpoken(v) ? ` spoken="${pillSpoken(v)}"` : ""}${pillTone(v) !== "deep-space" ? ` tone="${v.tone}"` : ""} quiet={${v.quiet}}${v.compact ? " compact" : ""}${v.info ? " info" : ""} />`,
    flutter: (v) => `AstrPill('${pillText(v)}'${pillSpoken(v) ? `, spoken: '${pillSpoken(v)}'` : ""}${pillTone(v) !== "deep-space" ? `, tone: ${dt(v)}` : ""}, quiet: ${v.quiet}${v.compact ? ", compact: true" : ""}${v.info ? ", info: true" : ""})`,
  },
  "rating-bars": {
    controls: [{ kind: "range", key: "lit", label: "Lit bars", min: 0, max: 5 }], initial: { lit: 3 }, column: true,
    preview: (v) => <AppRatingBars lit={Number(v.lit)} />,
    react: (v) => `<AppRatingBars lit={${v.lit}} count={5} />`, flutter: (v) => `AstrRatingBars(lit: ${v.lit}, count: 5)`,
  },
  screen: {
    controls: [{ kind: "toggle", key: "subtitle", label: "Subtitle" }, { kind: "toggle", key: "back", label: "Back action" }], initial: { subtitle: true, back: true }, column: true,
    preview: (v) => <ScreenPreview values={v} />,
    react: (v) => `<AppScreen header={<AppScreenHeader title="Objects"${v.subtitle ? ' subtitle="Tonight’s sky"' : ""}${v.back ? " onBack={goBack}" : ""} />}><AppSectionHeader label="Planets" /><AppListRow title="Jupiter" /></AppScreen>`,
    flutter: (v) => `AstrScreen(header: AstrScreenHeader(title: 'Objects'${v.subtitle ? ", subtitle: 'Tonight’s sky'" : ""}${v.back ? ", onBack: goBack, backIcon: TablerIcons.chevronLeft" : ""}), body: ListView(padding: AstrScreen.scrollPadding(context), children: const [AstrSectionHeader('Planets')]))`,
  },
  startup: {
    controls: [{ kind: "segment", key: "state", label: "State", options: [{ value: "loading", label: "Loading" }, { value: "error", label: "Critical error" }, { value: "fallback", label: "No step named" }] }, { kind: "segment", key: "step", label: "Real step", options: startupSteps }, { kind: "toggle", key: "retry", label: "Retry can recover" }, { kind: "toggle", key: "long", label: "Long failure text" }, { kind: "toggle", key: "short", label: "Short screen" }, { kind: "toggle", key: "ready", label: "App is ready" }, { kind: "toggle", key: "still", label: "Still preview" }],
    initial: { state: "loading", step: "sky", retry: true, long: false, short: false, ready: false, still: false }, column: true,
    preview: (v) => <StartupPreview key={`${v.state}-${v.retry}-${v.long}`} values={v} />,
    react: (v) => v.state === "error" ? `<AppStartup failure="${startupFailure(v)}"${v.retry ? " onRetry={retry}" : ""} ready={appReady} onLeaving={showLoader} onFinished={showHome} />` : v.state === "loading" ? `<AppStartup status="${startupStatus(v)}" ready={appReady} onLeaving={showLoader} onFinished={showHome} />` : "<AppStartup ready={appReady} onLeaving={showLoader} onFinished={showHome} />",
    flutter: (v) => v.state === "error" ? `AstrStartup(logo: const AssetImage('assets/icons/astr/astr-mark.png'), failure: '${startupFailure(v)}'${v.retry ? ", onRetry: retry" : ""}, ready: appReady, onLeaving: showLoader, onFinished: showHome)` : v.state === "loading" ? `AstrStartup(logo: const AssetImage('assets/icons/astr/astr-mark.png'), status: '${startupStatus(v)}', ready: appReady, onLeaving: showLoader, onFinished: showHome)` : "AstrStartup(logo: const AssetImage('assets/icons/astr/astr-mark.png'), ready: appReady, onLeaving: showLoader, onFinished: showHome)",
  },
  "list-row": {
    controls: [toneControl, { kind: "toggle", key: "selected", label: "Selected" }, { kind: "toggle", key: "disabled", label: "Disabled" }, { kind: "toggle", key: "pressable", label: "Pressable" }, { kind: "toggle", key: "subtitle", label: "Subtitle" }, { kind: "toggle", key: "icon", label: "Icon" }, { kind: "toggle", key: "selectedLabel", label: "Selected label" }, { kind: "toggle", key: "fullSubtitle", label: "Full subtitle" }, { kind: "toggle", key: "fullTitle", label: "Full title" }, { kind: "segment", key: "disclosure", label: "Disclosure", options: [{ value: "off", label: "Off" }, { value: "qualified", label: "Likely visible" }, { value: "shadow", label: "Partly in shadow" }, { value: "low", label: "Very low" }, { value: "clipped", label: "Clipped" }, { value: "unknown", label: "Visibility unknown" }] }, { kind: "toggle", key: "expanded", label: "Starts open (disclosure)" }, { kind: "segment", key: "visibility", label: "Visibility tag", options: visibilityOptions }, { kind: "segment", key: "tagTone", label: "Tag tone (visibility)", options: tagToneOptions }, { kind: "toggle", key: "trail", label: "Magnitude and chevron (visibility)" }, { kind: "toggle", key: "large", label: "Large text (disclosure, visibility)" }, { kind: "toggle", key: "narrow", label: "Narrow column (disclosure, visibility)" }], initial: { tone: "deep-space", selected: false, disabled: false, pressable: true, subtitle: true, icon: true, selectedLabel: false, fullSubtitle: false, fullTitle: false, disclosure: "off", expanded: false, visibility: "off", tagTone: "none", trail: true, large: false, narrow: false }, column: true,
    preview: (v) => v.disclosure === "off" ? <RowPreview key={`${v.selected}-${v.disabled}-${v.pressable}-${v.selectedLabel}-${v.fullSubtitle}-${v.fullTitle}-${v.visibility}-${v.tagTone}-${v.trail}-${v.large}-${v.narrow}`} values={v} /> : <PassRowPreview key={`${v.disclosure}-${v.expanded}`} values={v} />,
    react: (v) => v.disclosure !== "off" ? passReact(v) : v.visibility !== "off" ? visibilityReact(v) : `<AppListRow title="${rowTitle(v)}"${v.fullTitle ? " titleMaxLines={null}" : ""}${v.subtitle ? ` subtitle="${rowSubtitle(v)}"` : ""}${v.subtitle && v.fullSubtitle ? " subtitleMaxLines={null}" : ""}${v.icon ? ' glyph="pin"' : ""} selected={${v.selected}}${v.selectedLabel ? ' selectedLabel="Selected"' : ""} disabled={${v.disabled}} tone="${v.tone}"${v.pressable ? " onClick={openPlace}" : ""} />`,
    flutter: (v) => v.disclosure !== "off" ? passFlutter(v) : v.visibility !== "off" ? visibilityFlutter(v) : `AstrListRow(title: '${rowTitle(v)}'${v.fullTitle ? ", titleMaxLines: null" : ""}${v.subtitle ? `, subtitle: '${rowSubtitle(v)}'` : ""}${v.subtitle && v.fullSubtitle ? ", subtitleMaxLines: null" : ""}${v.icon ? ", icon: TablerIcons.mapPin" : ""}, selected: ${v.selected}${v.selectedLabel ? ", selectedLabel: 'Selected'" : ""}, enabled: ${!v.disabled}, tone: ${dt(v)}${v.pressable ? ", onPressed: openPlace" : ""})`,
  },
  "search-group": {
    controls: [
      { kind: "segment", key: "status", label: "Status", options: [{ value: "none", label: "None" }, { value: "searching", label: "Searching" }, { value: "timed-out", label: "Timed out" }, { value: "unreachable", label: "Couldn\u2019t reach" }, { value: "offline", label: "Offline" }, { value: "rate-limited", label: "Rate limited" }, { value: "paused", label: "Paused" }, { value: "unsupported", label: "Unsupported" }, { value: "not-available", label: "Not available" }, { value: "partial", label: "Partial" }, { value: "truncated", label: "Truncated" }, { value: "confirmed-miss", label: "Confirmed miss" }] },
      { kind: "toggle", key: "rows", label: "Rows" }, { kind: "toggle", key: "long", label: "Long text" }, { kind: "toggle", key: "large", label: "Large text" }, { kind: "toggle", key: "narrow", label: "Narrow column" },
    ],
    initial: { status: "timed-out", rows: true, long: false, large: false, narrow: false }, column: true,
    preview: (v) => <AppSearchGroupExample key={`${v.status}-${v.rows}-${v.long}-${v.large}-${v.narrow}`} name={String(v.status)} rows={Boolean(v.rows)} long={Boolean(v.long)} large={Boolean(v.large)} narrow={Boolean(v.narrow)} />,
    react: searchReact,
    flutter: searchFlutter,
  },
  "scope-line": {
    controls: [
      { kind: "segment", key: "scope", label: "Scope", options: [{ value: "searching", label: "Searching" }, { value: "searched", label: "Searched" }, { value: "offline", label: "Offline" }, { value: "satellites", label: "Satellites" }, { value: "index", label: "Name index" }, { value: "long", label: "Long" }] },
      { kind: "segment", key: "note", label: "Pill", options: [{ value: "none", label: "None" }, { value: "partial", label: "Partial" }, { value: "offline", label: "Offline" }, { value: "truncated", label: "Truncated" }] },
      { kind: "toggle", key: "large", label: "Large text" }, { kind: "toggle", key: "narrow", label: "Narrow column" },
    ],
    initial: { scope: "searched", note: "none", large: false, narrow: false }, column: true,
    preview: (v) => <AppScopeLineExample key={`${v.scope}-${v.note}-${v.large}-${v.narrow}`} scope={String(v.scope)} note={String(v.note)} large={Boolean(v.large)} narrow={Boolean(v.narrow)} />,
    react: (v) => sizedReact(`<AppScopeLine\n  text=${jsString(SCOPE_WORDS[String(v.scope)])}${scopeNote(v) ? `\n  note=${jsString(scopeNote(v).text)}\n  spokenNote=${jsString(scopeNote(v).spoken)}` : ""}\n/>`, v),
    flutter: (v) => sizedDart(`AstrScopeLine(\n  ${dartString(SCOPE_WORDS[String(v.scope)])}${scopeNote(v) ? `,\n  note: ${dartString(scopeNote(v).text)},\n  spokenNote: ${dartString(scopeNote(v).spoken)},` : ","}\n)`, v),
  },
  "event-row": {
    controls: [
      { kind: "segment", key: "state", label: "Event", options: [{ value: "informational", label: "Informational" }, { value: "rateable", label: "Rateable" }, { value: "pending", label: "Pending" }, { value: "no-clouds", label: "Clouds not included" }, { value: "too-cloudy", label: "Too cloudy" }] },
      { kind: "toggle", key: "map", label: "Map button" }, { kind: "toggle", key: "longName", label: "Long name" }, { kind: "toggle", key: "large", label: "Large text" }, { kind: "toggle", key: "narrow", label: "Narrow column" },
    ],
    initial: { state: "rateable", map: true, longName: false, large: false, narrow: false }, column: true,
    preview: (v) => <EventPreview key={`${v.state}-${v.map}-${v.longName}-${v.large}-${v.narrow}`} values={v} />,
    react: eventReact,
    flutter: eventFlutter,
  },
  "forecast-day-row": {
    controls: [
      { kind: "segment", key: "state", label: "Night", options: [{ value: "covered", label: "Covered" }, { value: "beyond", label: "Beyond coverage" }, { value: "failed", label: "Weather failed" }, { value: "unsupported", label: "Date not supported" }, { value: "no-night", label: "No night" }, { value: "loading", label: "Loading" }] },
      { kind: "toggle", key: "selected", label: "Selected" }, { kind: "toggle", key: "longText", label: "Longest words" }, { kind: "toggle", key: "large", label: "Large text" }, { kind: "toggle", key: "narrow", label: "Narrow column" },
    ],
    initial: { state: "covered", selected: false, longText: false, large: false, narrow: false }, column: true,
    preview: (v) => <ForecastPreview key={`${v.state}-${v.selected}-${v.longText}-${v.large}-${v.narrow}`} values={v} />,
    react: forecastReact,
    flutter: forecastFlutter,
  },
  "event-list": {
    controls: [
      { kind: "segment", key: "state", label: "State", options: [{ value: "events", label: "Events" }, { value: "loading", label: "Loading" }, { value: "empty", label: "Empty" }, { value: "failure", label: "Failure" }, { value: "unsupported", label: "Unsupported" }, { value: "no-night", label: "No night" }] },
      { kind: "toggle", key: "dates", label: "Date column (Upcoming events)" }, { kind: "toggle", key: "noWeather", label: "Clouds not included" }, { kind: "toggle", key: "retry", label: "Retry (failure)" },
      { kind: "toggle", key: "large", label: "Large text" }, { kind: "toggle", key: "narrow", label: "Narrow column" },
    ],
    initial: { state: "events", dates: true, noWeather: false, retry: true, large: false, narrow: false }, column: true,
    preview: (v) => <EventListPreview key={`${v.state}-${v.dates}-${v.noWeather}-${v.retry}-${v.large}-${v.narrow}`} values={v} />,
    react: listReact,
    flutter: listFlutter,
  },
  "guidance-card": {
    controls: [
      { kind: "segment", key: "state", label: "State", options: [{ value: "loading", label: "Loading" }, { value: "visible-now", label: "Visible now" }, { value: "best-later", label: "Best later" }, { value: "no-clouds", label: "Clouds not included" }, { value: "no-window", label: "No window" }, { value: "too-cloudy", label: "Too cloudy" }, { value: "unknown-brightness", label: "Brightness unknown" }, { value: "unavailable", label: "Unavailable" }, { value: "orbit", label: "No position" }] },
      { kind: "toggle", key: "large", label: "Large text" }, { kind: "toggle", key: "narrow", label: "Narrow column" },
    ],
    initial: { state: "visible-now", large: false, narrow: false }, column: true,
    preview: (v) => <AppGuidanceCardExample key={`${v.state}-${v.large}-${v.narrow}`} name={String(v.state)} large={Boolean(v.large)} narrow={Boolean(v.narrow)} />,
    react: guidanceReact,
    flutter: guidanceFlutter,
  },
  "choice-group": {
    controls: [toneControl, { kind: "segment", key: "selected", label: "Selected", options: choices }, { kind: "toggle", key: "scroll", label: "Horizontal scroll" }], initial: { tone: "deep-space", selected: "planets", scroll: false }, column: true,
    preview: (v) => <ChoicePreview key={`${v.selected}-${v.scroll}-${v.tone}`} values={v} />,
    react: (v) => `<AppChoiceGroup choices={categories} selected="${v.selected}" onSelected={setCategory} scroll={${v.scroll}} tone="${v.tone}" />`,
    flutter: (v) => `AstrChoiceGroup<String>(choices: const [AstrChoice(value: 'planets', label: 'Planets'), AstrChoice(value: 'stars', label: 'Stars'), AstrChoice(value: 'clusters', label: 'Clusters')], selected: '${v.selected}', onSelected: setCategory, scroll: ${v.scroll}, tone: ${dt(v)})`,
  },
  readout: {
    controls: [{ kind: "segment", key: "state", label: "State", options: dataStates }, { kind: "toggle", key: "grid", label: "Grid" }, { kind: "toggle", key: "meter", label: "Meter" }, { kind: "toggle", key: "detail", label: "Detail" }, { kind: "toggle", key: "badge", label: "Badge (Visibility)" }, { kind: "toggle", key: "bars", label: "Rating bars (Visibility)" }, { kind: "toggle", key: "placeholder", label: "Placeholder (--)" }, { kind: "segment", key: "pass", label: "ISS pass", options: [{ value: "off", label: "Off" }, { value: "position", label: "Position" }, { value: "next", label: "Next pass" }, { value: "mixed", label: "Mixed" }, { value: "clipped", label: "Clipped" }, { value: "withheld", label: "Withheld" }, { value: "loading", label: "Loading" }] }, { kind: "toggle", key: "large", label: "Large text (ISS pass)" }, { kind: "toggle", key: "narrow", label: "Narrow column (ISS pass)" }], initial: { state: "data", grid: true, meter: true, detail: true, badge: false, bars: false, placeholder: false, pass: "off", large: false, narrow: false }, column: true,
    preview: (v) => {
      if (v.pass !== "off") return <PassReadoutsPreview values={v} />;
      const visibility = Boolean(v.badge || v.bars);
      const cell = visibility
        ? <AppReadout label="Visibility" value="Rural Sky" state={v.state as ReadoutState} badge={v.badge ? "Zone 3" : undefined} bars={v.bars ? 3 : undefined} detail={v.detail ? visibilityDetail(v) : undefined} placeholder={v.placeholder ? "--" : undefined} />
        : <AppReadout label="Altitude" value="58°" state={v.state as ReadoutState} meter={v.meter ? 0.65 : undefined} detail={v.detail ? readoutDetail(v) : undefined} placeholder={v.placeholder ? "--" : undefined} />;
      return v.grid ? <AppReadoutGrid>{cell}<AppReadout label="Cloud" value="12%" state={v.state as ReadoutState} /></AppReadoutGrid> : cell;
    },
    react: (v) => {
      if (v.pass !== "off") return passReadoutsReact(v);
      const body = v.badge || v.bars
        ? `<AppReadout label="Visibility" value="Rural Sky" state="${v.state}"${v.badge ? ' badge="Zone 3"' : ""}${v.bars ? " bars={3}" : ""}${v.detail ? ` detail="${visibilityDetail(v)}"` : ""}${v.placeholder ? ' placeholder="--"' : ""} />`
        : `<AppReadout label="Altitude" value="58°" state="${v.state}"${v.meter ? " meter={0.65}" : ""}${v.detail ? ` detail="${readoutDetail(v)}"` : ""}${v.placeholder ? ' placeholder="--"' : ""} />`;
      return `${v.grid ? "<AppReadoutGrid>" : ""}${body}${v.grid ? "</AppReadoutGrid>" : ""}`;
    },
    flutter: (v) => {
      if (v.pass !== "off") return passReadoutsFlutter(v);
      const body = v.badge || v.bars
        ? `AstrReadout(label: 'Visibility', value: 'Rural Sky', state: AstrDataState.${v.state}${v.badge ? ", badge: 'Zone 3'" : ""}${v.bars ? ", bars: 3" : ""}${v.detail ? `, detail: '${visibilityDetail(v)}'` : ""}${v.placeholder ? ", placeholder: '--'" : ""})`
        : `AstrReadout(label: 'Altitude', value: '58°', state: AstrDataState.${v.state}${v.meter ? ", meter: 0.65" : ""}${v.detail ? `, detail: '${readoutDetail(v)}'` : ""}${v.placeholder ? ", placeholder: '--'" : ""})`;
      return `${v.grid ? "AstrReadoutGrid(children: [" : ""}${body}${v.grid ? "])" : ""}`;
    },
  },
  status: {
    controls: [{ kind: "segment", key: "scenario", label: "Use", options: [{ value: "standalone", label: "Status" }, { value: "forecast-unsupported", label: "Forecast date" }, { value: "forecast-recoverable", label: "Forecast Retry" }] }, { kind: "segment", key: "kind", label: "Kind", options: options("loading", "empty", "offline", "unavailable", "error") }, { kind: "toggle", key: "action", label: "Retry action" }, { kind: "toggle", key: "detail", label: "Detail" }], initial: { kind: "unavailable", action: true, detail: true, scenario: "standalone" }, column: true,
    preview: (v) => v.scenario === "standalone" ? <StatusPreview key={`${v.kind}-${v.action}`} values={v} /> : <ForecastStatusPreview key={String(v.scenario)} values={v} />,
    react: (v) => {
      if (v.scenario === "standalone") return `<AppStatus kind="${v.kind}" title="${statusTitles[v.kind as StatusKind]}"${v.detail ? ' detail="Try again when a connection is available."' : ""}${v.action ? ` actionLabel="Retry" onAction={retry} actionBusy={retrying}` : ""} />`;
      const note = forecastNote(v);
      const status = v.scenario === "forecast-recoverable" ? `<AppStatus kind="error" title="${note.text}" actionLabel="Retry" onAction={retry} actionBusy={retrying} />\n` : "";
      return `${status}<AppListRow title="Today" subtitle="Jun 30 · Cloud 20% · Moon 25% lit" trailing={rating} />\n<AppListRow title="Thursday" subtitle="Jul 1 · Cloud 20% · Moon --% lit" trailing={<AppPill text="${note.text}"${note.spoken ? ` spoken="${note.spoken}"` : ""} quiet info />} />`;
    },
    flutter: (v) => {
      if (v.scenario === "standalone") return `AstrStatus(kind: AstrStatusKind.${v.kind}, title: '${statusTitles[v.kind as StatusKind]}'${v.detail ? ", detail: 'Try again when a connection is available.'" : ""}${v.action ? ", actionLabel: 'Retry', onAction: retry, actionBusy: retrying" : ""})`;
      const note = forecastNote(v);
      const status = v.scenario === "forecast-recoverable" ? `  AstrStatus(kind: AstrStatusKind.error, title: '${note.text}', actionLabel: 'Retry', onAction: retry, actionBusy: retrying),\n` : "";
      return `Column(spacing: AstrSpace.f8, children: [\n${status}  AstrListRow(title: 'Today', subtitle: 'Jun 30 · Cloud 20% · Moon 25% lit', trailing: rating),\n  AstrListRow(title: 'Thursday', subtitle: 'Jul 1 · Cloud 20% · Moon --% lit', trailing: AstrPill('${note.text}', quiet: true, info: true${note.spoken ? `, spoken: '${note.spoken}'` : ""})),\n])\n// The app builds the pill with ForecastScreen.nightNote(day).`;
    },
  },
  toast: {
    controls: [{ kind: "segment", key: "kind", label: "Kind", options: options("info", "error") }, { kind: "toggle", key: "long", label: "Long text" }, { kind: "range", key: "duration", label: "Duration", min: 3, max: 5, unit: " s" }], initial: { kind: "info", long: false, duration: 3 }, column: true,
    preview: (v) => <FeedbackPreview name="toast" values={v} />,
    react: (v) => `<AppToast message="${toastMessage(v)}" kind="${v.kind}" duration={${Number(v.duration) * 1000}} onDismiss={dismiss} />`,
    flutter: (v) => `showAstrToast(context, '${toastMessage(v)}', kind: AstrToastKind.${v.kind}, duration: const Duration(seconds: ${v.duration}))`,
  },
  sheet: {
    controls: [{ kind: "toggle", key: "expand", label: "Golden snap height" }, { kind: "segment", key: "snap", label: "Snap", options: options("minor", "major", "tall") }, { kind: "toggle", key: "subtitle", label: "Subtitle" }, { kind: "toggle", key: "footer", label: "Footer" }, { kind: "toggle", key: "trailing", label: "Trailing Refresh tile" }, { kind: "range", key: "rows", label: "Rows", min: 1, max: 8 }], initial: { expand: true, snap: "tall", subtitle: true, footer: false, trailing: false, rows: 3 },
    preview: (v) => <FeedbackPreview name="sheet" values={v} />,
    react: (v) => `<AppSheet open={open} title="Choose a place" expand={${v.expand}} snap="${v.snap}"${v.trailing ? " trailing={<button type=\"button\" className=\"app-ui app-button is-glass is-sm\" onClick={refresh}>Refresh</button>}" : ""}${v.subtitle ? ' subtitle="Saved observing locations"' : ""}${v.footer ? " footer={<><AppButton variant=\"glass\" onClick={close}>Cancel</AppButton><AppButton onClick={save}>Done</AppButton></>}" : ""} onClose={close}>{rows}</AppSheet>`,
    flutter: (v) => `showAstrSheet<void>(context: context, builder: (context) => AstrSheet(title: 'Choose a place', closeIcon: TablerIcons.x, expand: ${v.expand}${v.trailing ? ", trailing: [AstrGlassTile(icon: TablerIcons.refresh, label: 'Refresh', tone: AstrTone.spaceGrey, size: AstrTileSize.sm, onPressed: refresh)]" : ""}${v.subtitle ? ", subtitle: 'Saved observing locations'" : ""}${v.footer ? ", footer: Row(spacing: AstrSpace.f8, children: [Expanded(child: AstrGlassButton(label: 'Cancel', variant: AstrButtonVariant.glass, onPressed: close)), Expanded(child: AstrGlassButton(label: 'Done', onPressed: save))])" : ""}, children: rows))\n// Expanding Flutter sheets open at the tall share (AstrLayout.major × (1 + AstrLayout.minor)) and drag between minor, major and tall.\n// The header's tiles (trailing and close) sit AstrSpace.f3 apart in AstrTone.spaceGrey, drawn 34 with no 55 hit area.`,
  },
  dialog: {
    controls: [{ kind: "segment", key: "usage", label: "Usage", options: [{ value: "gps", label: "GPS guidance" }, { value: "recovery", label: "Location recovery" }, { value: "delete", label: "Delete place" }] }, toneControl, { kind: "segment", key: "cancelLabel", label: "Cancel label", options: [{ value: "cancel", label: "Cancel" }, { value: "keep", label: "Keep place" }] }], initial: { usage: "gps", cancelLabel: "cancel", tone: "oxygen-airglow" },
    preview: (v) => <FeedbackPreview name="dialog" values={v} />,
    react: (v) => v.usage === "recovery" ? '<AppDialog open={open} title="Couldn’t find your location" message="Choose a place manually or try again." confirmLabel="Choose location" cancelLabel="Try again" confirmTone="deep-space" stackActions dismissible={false} onActionResult={handleActionResult} />' : v.usage === "gps" ? '<AppDialog open={open} title="Location services are off" message="Turn on location services in your device settings to use your current location. You can also choose a place manually." confirmLabel="Understood" cancelLabel="Ignore" confirmTone="deep-space" onActionResult={handleActionResult} />' : `<AppDialog open={open} title="Delete this place?" message="This removes the saved place." confirmLabel="Delete" cancelLabel="${v.cancelLabel === "keep" ? "Keep place" : "Cancel"}" confirmTone="${v.tone}" onResult={handleResult} />`,
    flutter: (v) => v.usage === "recovery" ? "final result = await showAstrDialogResult(context: context, title: 'Couldn’t find your location', message: 'Choose a place manually or try again.', confirmLabel: 'Choose location', cancelLabel: 'Try again', stackActions: true, dismissible: false);" : v.usage === "gps" ? "final result = await showAstrDialogResult(context: context, title: 'Location services are off', message: 'Turn on location services in your device settings to use your current location. You can also choose a place manually.', confirmLabel: 'Understood', cancelLabel: 'Ignore');" : `final confirmed = await showAstrDialog(context: context, title: 'Delete this place?', message: 'This removes the saved place.', confirmLabel: 'Delete', cancelLabel: '${v.cancelLabel === "keep" ? "Keep place" : "Cancel"}', confirmTone: ${dt(v)});`,
  },
  "graph-primitives": {
    controls: [{ kind: "toggle", key: "cloud", label: "Cloud curve" }, { kind: "toggle", key: "moon", label: "Moon curve" }, { kind: "toggle", key: "now", label: "Now marker" }], initial: { cloud: true, moon: true, now: true }, column: true,
    preview: (v) => <AppConditionsGraph layers={{ cloud: Boolean(v.cloud), moon: Boolean(v.moon), now: Boolean(v.now) }} />,
    react: (v) => `<AppConditionsGraph layers={{ cloud: ${v.cloud}, moon: ${v.moon}, now: ${v.now} }} />\n// smooth, GraphPill, NowMarker and GRAPH supply the primitives.`,
    flutter: () => "AstrGraph.paintGrid(canvas, plot);\nfinal curve = AstrGraph.smooth(points);\nAstrGraph.paintNowMarker(canvas, x: nowX, top: markerTop, bottom: plot.height);",
  },
  "graph-legend": {
    controls: [toneControl, { kind: "segment", key: "set", label: "Layers", options: options("all", "weather", "object") }], initial: { tone: "deep-space", set: "all" }, column: true,
    preview: (v) => <AppLegend items={v.set === "all" ? legendItems : v.set === "weather" ? legendItems.slice(0, 4) : legendItems.filter((item) => item.kind === "object" || item.kind === "moon")} objectTone={tone(v)} />,
    react: (v) => `<AppLegend items={layers} objectTone="${v.tone}" />`, flutter: (v) => `AstrLegend(items: const [AstrLegendItem(label: 'Object', kind: AstrLegendKind.object), AstrLegendItem(label: 'Moon', kind: AstrLegendKind.moon)], objectTone: ${dt(v)})`,
  },
  "graph-chrome": {
    controls: [toneControl, { kind: "toggle", key: "tooltip", label: "Tooltip" }], initial: { tone: "deep-space", tooltip: true }, column: true,
    preview: (v) => <AppGraphChrome wash={tone(v)} tooltip={Boolean(v.tooltip)} />,
    react: (v) => `<AppGraphChrome title="Jupiter" wash="${v.tone}" tooltip={${v.tooltip}} />`,
    flutter: (v) => `Column(children: [AstrGraphHead(title: 'Jupiter', legend: legend), AstrGraphFrame(wash: ${dt(v)}, child: plot), const AstrGraphAxis(labels: ['18:00', '00:00', '06:00'])${v.tooltip ? `, AstrGraphTooltip(title: '00:00', value: '58° altitude', tone: ${dt(v)})` : ""}])`,
  },
  "hourly-forecast": {
    controls: [{ kind: "toggle", key: "empty", label: "Empty" }, { kind: "toggle", key: "now", label: "Current hour" }, { kind: "toggle", key: "note", label: "Note" }, { kind: "toggle", key: "tints", label: "Cloud and seeing tints" }], initial: { empty: false, now: true, note: true, tints: false }, column: true,
    preview: (v) => <AppHourlyList title="Hourly forecast" note={v.note ? "Example values, formatted by the caller" : undefined} hours={v.empty ? [] : hourRows(Boolean(v.now), Boolean(v.tints))} />,
    react: (v) => `<AppHourlyList title="Hourly forecast" hours={${v.empty ? "[]" : "hours"}}${v.note ? ' note="Example values"' : ""} />${v.tints ? "\n// AppHour: { time: '21:00', cloud: '12%', ..., seeing: 'Good', cloudTone: 'aurora-green', seeingTone: 'aurora-green' }" : ""}`,
    flutter: (v) => `AstrHourlyList(title: 'Hourly forecast', hours: ${v.empty ? "const []" : "hours"}${v.note ? ", note: 'Example values'" : ""})\n// AstrHour(time: '21:00', cloud: '12%', temperature: '8°', wind: '4 km/h', seeing: 'Good'${v.tints ? ",\\n//   cloudColor: AstrTone.auroraGreen.color, seeingColor: AstrTone.auroraGreen.color" : ""}, now: ${v.now})`,
  },
  "sky-path-panel": {
    controls: [
      { kind: "segment", key: "state", label: "State", options: [{ value: "path", label: "Path" }, { value: "calculating", label: "Calculating" }, { value: "unavailable", label: "Unavailable" }] },
      { kind: "toggle", key: "previous", label: "Previous night" }, { kind: "toggle", key: "next", label: "Next night" },
      { kind: "toggle", key: "large", label: "Large text" }, { kind: "toggle", key: "narrow", label: "Narrow column" },
    ],
    initial: { state: "path", previous: true, next: true, large: false, narrow: false }, column: true,
    preview: (v) => <AppSkyPathPanelExample key={`${v.state}-${v.previous}-${v.next}-${v.large}-${v.narrow}`} state={String(v.state)} previous={Boolean(v.previous)} next={Boolean(v.next)} />,
    react: (v) => sizedReact(v.state === "path"
      ? `<AppSkyPathPanel\n  title="Kochab \u00b7 Preview"\n  moment="27 Dec \u00b7 23:50 \u00b7 19\u00b0 NNE"\n  altitudes={altitudes}\n  index={index}\n  nowIndex={nowIndex}\n  label={moment}\n  onChange={setIndex}\n  axis={["27 Dec", "Noon to noon", "28 Dec"]}\n  onNow={backToLive}\n  onClose={close}${v.previous ? "\n  onPreviousNight={previousNight}" : ""}${v.next ? "\n  onNextNight={nextNight}" : ""}\n/>`
      : `<AppSkyPathPanel\n  message=${jsString(v.state === "calculating" ? "Calculating the path of Kochab\u2026" : "Path unavailable for this night")}\n  onNow={backToLive}\n  onClose={close}\n/>`, v),
    flutter: (v) => sizedDart(v.state === "path"
      ? `AstrSkyPathPanel(\n  title: 'Kochab \u00b7 Preview',\n  moment: '27 Dec \u00b7 23:50 \u00b7 19\u00b0 NNE',\n  altitudes: altitudes,\n  index: index,\n  nowIndex: nowIndex,\n  labelForIndex: describe,\n  onChanged: scrub,\n  axisLabels: const <String>['27 Dec', 'Noon to noon', '28 Dec'],\n  onNow: backToLive,\n  onClose: close,${v.previous ? "\n  onPreviousNight: previousNight," : ""}${v.next ? "\n  onNextNight: nextNight," : ""}\n)`
      : `AstrSkyPathPanel(\n  message: ${dartString(v.state === "calculating" ? "Calculating the path of Kochab\u2026" : "Path unavailable for this night")},\n  onNow: backToLive,\n  onClose: close,\n)`, v),
  },
  "sky-map-header": {
    controls: [
      { kind: "segment", key: "state", label: "State", options: [{ value: "live", label: "Live place" }, { value: "moment", label: "Chosen moment" }, { value: "night", label: "Chosen night" }, { value: "bare", label: "No place" }] },
      { kind: "toggle", key: "large", label: "Large text" }, { kind: "toggle", key: "narrow", label: "Narrow column" },
    ],
    initial: { state: "live", large: false, narrow: false }, column: true,
    preview: (v) => <AppSkyMapHeaderExample key={`${v.state}-${v.large}-${v.narrow}`} state={String(v.state)} />,
    react: (v) => sizedReact(v.state === "bare" ? `<AppSkyMapHeader onBack={back} />` : `<AppSkyMapHeader\n  line=${jsString(headerLine(v))}${v.state === "live" ? "" : "\n  lineMaxLines={2}"}\n  onBack={back}\n  onNight={chooseNight}${v.state === "night" ? "\n  nightFilled" : ""}\n  onSatellites={toggleSatellites}\n  satellitesOn={satellites}\n  onConstellations={toggleArt}\n  constellationsOn={art}\n/>`, v),
    flutter: (v) => sizedDart(v.state === "bare" ? `AstrSkyMapHeader(onBack: back)` : `AstrSkyMapHeader(\n  line: ${dartString(headerLine(v))},${v.state === "live" ? "" : "\n  lineMaxLines: 2,"}\n  onBack: back,\n  onNight: chooseNight,${v.state === "night" ? "\n  nightFilled: true," : ""}\n  onSatellites: toggleSatellites,\n  satellitesOn: satellites,\n  onConstellations: toggleArt,\n  constellationsOn: art,\n)`, v),
  },
  "sky-compass": {
    controls: [
      { kind: "range", key: "heading", label: "Heading", min: 0, max: 315, step: 45, unit: "\u00b0" },
      { kind: "toggle", key: "following", label: "Following the phone" },
    ],
    initial: { heading: 0, following: false },
    preview: (v) => <AppSkyCompassExample key={`${v.heading}-${v.following}`} heading={Number(v.heading)} following={Boolean(v.following)} />,
    react: (v) => `<AppSkyCompass heading={${Number(v.heading)}}${v.following ? " following" : ""} onSearch={search} />`,
    flutter: (v) => `AstrSkyCompass(\n  heading: ${Number(v.heading)} * math.pi / 180,${v.following ? "\n  following: true," : ""}\n  onSearch: search,\n)`,
  },
  "sky-map": {
    controls: [
      { kind: "toggle", key: "pattern", label: "Constellation" }, { kind: "toggle", key: "path", label: "Sky path" },
      { kind: "toggle", key: "satellites", label: "Satellites" }, { kind: "toggle", key: "horizon", label: "Horizon" },
    ],
    initial: { pattern: true, path: true, satellites: true, horizon: true }, column: true,
    preview: (v) => <AppSkyMapCanvas pattern={Boolean(v.pattern)} path={Boolean(v.path)} satellites={Boolean(v.satellites)} horizon={Boolean(v.horizon)} />,
    react: (v) => `<AppSkyMapCanvas${v.pattern ? "" : " pattern={false}"}${v.path ? "" : " path={false}"}${v.satellites ? "" : " satellites={false}"}${v.horizon ? "" : " horizon={false}"} />`,
    flutter: () => `// The canvas is drawn by SkyMapPainter (lib/features/sky_map/sky_map_painter.dart), not by a widget:\nCustomPaint(painter: SkyMapPainter(map))`,
  },
};

/** The pill playground's words: a zone, a pinned place, or the statement an info pill carries under the time cells. */
function pillText(v: Values): string {
  return v.text === "note" ? "Moonset unavailable today" : v.text === "pinned" ? "Pinned" : v.text === "aqi" ? "US AQI 42" : "Zone 3";
}

/** The full reading of the US AQI example: the tint is supplementary, so the words and the spoken label carry the category. */
const pillSpoken = (v: Values) => v.text === "aqi" ? "US AQI 42, Good" : undefined;
const pillTone = (v: Values) => v.tone as PillTone;

/** The static preview of a component: its initial values, with any `values` of a variant laid over them. */
export function ComponentPreview({ name, values }: { name: string; values?: Values }) {
  const config = COMPONENT_CONFIGS[name];
  if (!config) throw new Error(`Unknown component preview: ${name}`);
  return <>{config.preview({ ...config.initial, ...values })}</>;
}
