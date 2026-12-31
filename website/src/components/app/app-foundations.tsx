"use client";

import { useId, type ButtonHTMLAttributes, type ReactNode } from "react";
import { AppButton, Glyph, type GlyphName } from "./app-icons";
import { TONE_INK, TONE_STOP, type PillTone, type Tone } from "./tokens";
import "./app-ui.css";

export function AppTheme({ children }: { children: ReactNode }) {
  return <div className="app-ui app-ground">{children}</div>;
}

export function AppPressable({ tone = "deep-space", children, className = "", ...props }: ButtonHTMLAttributes<HTMLButtonElement> & { tone?: Tone }) {
  return <button {...props} type="button" className={`app-ui app-pressable ${className}`} style={{ ...props.style, ["--tone" as string]: `var(--color-${TONE_STOP[tone]})` }}>{children}</button>;
}

export function AppFocusRing({ visible, children }: { visible: boolean; children: ReactNode }) {
  return <span className={`app-ui app-focus-ring${visible ? " is-visible" : ""}`}>{children}</span>;
}

export function AppHitTarget({ children }: { children: ReactNode }) {
  return <span className="app-hit-target" onClick={(event) => {
    if (event.target === event.currentTarget) event.currentTarget.querySelector<HTMLButtonElement>("button")?.click();
  }}>{children}</span>;
}

export type SpinnerShape = "ring" | "logo";

/**
 * The loading mark in the accent, named Loading. The ring is the ordinary mark; the logo draws the mark image (`logo`, the
 * Astr mark by default) with no container, rising and settling then turning once about the vertical axis. The startup hand-off
 * uses the logo.
 */
export function AppSpinner({ still = false, shape = "ring", logo = "/astr-mark.png" }: { still?: boolean; shape?: SpinnerShape; logo?: string } = {}) {
  return <span className={`app-spinner${shape === "logo" ? " is-logo" : ""}${still ? " is-still" : ""}`} role="status" aria-label="Loading">
    {/* eslint-disable-next-line @next/next/no-img-element */}
    {shape === "logo" && <img src={logo} alt="" />}
  </span>;
}

/**
 * Pill. `compact` is the form at the end of a readout head: its own line height, no vertical padding, the stroke outside.
 * `info` is a plain statement about the content above it, such as "Moonset unavailable today": the info mark before the
 * words, which may wrap. The mark is hidden from assistive technology, so the words are read alone. `spoken` is what
 * assistive technology reads in place of short words that need their context, such as "Moon phase not supported for
 * this date" for "Not supported": the words are drawn and hidden from it, and `spoken` is read and not drawn.
 * `tone` is optional and limited to deep-space (the default look), aurora-green, sodium-airglow and oxygen-airglow: the
 * stroke is the tone's stop, the fill that stop at the magnitude-four step and the words the tone palette's 50. A quiet
 * pill ignores it. The tint is supplementary: the words (and `spoken`, the full reading such as "US AQI 42, Good") carry
 * the meaning, so it survives the red overlay. The toned pill is as static as any pill.
 */
export function AppPill({ text, quiet = false, compact = false, info = false, id, spoken, tone }: { text: string; quiet?: boolean; compact?: boolean; info?: boolean; id?: string; spoken?: string; tone?: PillTone }) {
  const toned = tone !== undefined && !quiet;
  const classes = `app-ui app-zone-pill${quiet ? " is-quiet" : ""}${toned ? " is-toned" : ""}${compact ? " is-compact" : ""}${info ? " is-info" : ""}`;
  const style = toned ? { ["--tone" as string]: `var(--color-${TONE_STOP[tone]})`, ["--tone-ink" as string]: `var(--color-${TONE_INK[tone]})` } : undefined;
  const words = spoken ? <><span aria-hidden="true">{text}</span><span className="app-sr-only">{spoken}</span></> : text;
  return info
    ? <span id={id} className={classes} style={style}><Glyph name="info-circle" /><span>{words}</span></span>
    : <span id={id} className={classes} style={style}>{words}</span>;
}

export function AppRatingBars({ lit, count = 5 }: { lit: number; count?: number }) {
  return <div className="app-ui app-rating" role="img" aria-label={`${lit} of ${count}`}>
    {Array.from({ length: count }, (_, index) => <i key={index} className={index < lit ? "on" : undefined} />)}
  </div>;
}

/** The header scrolls with the page in the browser; `pinned` (AstrScreen pinned) stays at the top of the scroll area once the header has gone. */
export function AppScreen({ header, pinned, children }: { header?: ReactNode; pinned?: ReactNode; children: ReactNode }) {
  return <AppTheme><div className="app-screen">{header}{pinned && <div className="app-screen-pinned">{pinned}</div>}<div className="app-screen-body">{children}</div></div></AppTheme>;
}

export function AppScreenHeader({ title, subtitle, onBack, actions }: { title: string; subtitle?: string; onBack?: () => void; actions?: ReactNode }) {
  return <header className="app-screen-header">
    {onBack && <div className="app-screen-header-start"><AppHitTarget><AppButton glyph="chevron-left" variant="glass" size="sm" onClick={onBack}>Back</AppButton></AppHitTarget></div>}
    <div className="app-screen-header-copy"><h3>{title}</h3>{subtitle && <p className="app-body">{subtitle}</p>}</div>
    {actions && <div className="app-screen-header-end">{actions}</div>}
  </header>;
}

/** `large` is centred at the title step, for the heading of a card that is a section of its own; `trailing` sits at the end and never moves it. */
export function AppSectionHeader({ label, trailing, large = false }: { label: string; trailing?: ReactNode; large?: boolean }) {
  return <div className={`app-section-header${large ? " is-large" : ""}`}><h4>{label}</h4>{trailing}</div>;
}

/** The fields of the visibility slot of a list row (see RowVisibilityTag). */
export type RowVisibility = { label: string; window?: string; note?: string; quiet?: boolean; spoken?: string; tone?: PillTone };

/**
 * List row. A selected row is marked by the tone edge and wash and reported as selected (aria-pressed); `selectedLabel` is an optional pill, none by default.
 * The title shows up to `titleMaxLines` lines, one by default; null shows every line, for a name that must never be cut (an event name).
 * The subtitle shows up to `subtitleMaxLines` lines, two by default; null shows every line, for a sentence that must never be cut at large text.
 * `text` is how large the words are: the detail (the subtitle, and the window and note of the slot) is one step up when medium.
 * `spokenSubtitle` is heard in place of the subtitle, for units and compass points in full.
 * `leading` is a mark at the start in place of `glyph`, held in a 55 square (a decorative round icon tile, as the event row draws); `glyph` wins when both are given.
 * `visibility` is the optional visibility slot under the identity (see RowVisibilityTag): one tag pill and a separate local window on a line as wide as the row, indented past the glyph, so the row keeps its trailing magnitude and chevron without narrowing it.
 * A defined `expanded` makes the row a disclosure: it reports aria-expanded, draws its own chevron, shows the whole subtitle, and is
 * named `label` with its own words as the description. `detailsId` names the element it controls while that element is drawn.
 */
export function AppListRow({ title, titleMaxLines = 1, subtitle, subtitleMaxLines = 2, spokenSubtitle, visibility, glyph, leading, trailing, selected, selectedLabel, disabled, tone = "deep-space", expanded, label, detailsId, text = "regular", onClick }: {
  text?: "regular" | "medium"; title: string; titleMaxLines?: number | null; subtitle?: string; subtitleMaxLines?: number | null; spokenSubtitle?: string; visibility?: RowVisibility; glyph?: GlyphName; leading?: ReactNode; trailing?: ReactNode; selected?: boolean; selectedLabel?: string; disabled?: boolean; tone?: Tone; expanded?: boolean; label?: string; detailsId?: string; onClick?: () => void;
}) {
  const copyId = useId();
  const disclosure = expanded !== undefined;
  const lines = disclosure ? null : subtitleMaxLines;
  const subtitleClass = lines === null ? "app-label-sm is-full" : "app-label-sm";
  const subtitleStyle = lines !== null && lines !== 2 ? { ["--subtitle-lines" as string]: lines } : undefined;
  const titleLines = disclosure ? null : titleMaxLines;
  const headingClass = titleLines === null ? "app-heading is-full" : "app-heading";
  const headingStyle = titleLines !== null && titleLines !== 1 ? { ["--title-lines" as string]: titleLines } : undefined;
  const words = spokenSubtitle ? <><span aria-hidden="true">{subtitle}</span><span className="app-sr-only">{spokenSubtitle}</span></> : subtitle;
  const end = trailing || (selected && selectedLabel) || disclosure;
  // A --:-- in the title moves to the next line whole, never split at its hyphens.
  const heading = title.split("--:--").flatMap((part, index) => index ? [<span key={index} className="app-nowrap">--:--</span>, part] : [part]);
  const body = <>{glyph ? <span className="app-row-mark"><Glyph name={glyph} /></span> : leading && <span className="app-row-lead">{leading}</span>}<span id={copyId} className="app-row-copy"><span className={headingClass} style={headingStyle}>{heading}</span>{subtitle && <span className={subtitleClass} style={subtitleStyle}>{words}</span>}</span>{end && <span className="app-row-end">{trailing}{selected && selectedLabel && <AppPill text={selectedLabel} />}{disclosure && <Glyph name={expanded ? "chevron-up" : "chevron-down"} />}</span>}{visibility && <RowVisibilityTag {...visibility} indented={Boolean(glyph || leading)} />}</>;
  const rowClass = `app-list-row${visibility ? " has-visibility" : ""}${text === "regular" ? "" : ` is-text-${text}`}`;
  return onClick
    ? <AppPressable className={rowClass} tone={tone} aria-pressed={selected} aria-expanded={expanded} aria-controls={detailsId} aria-label={label} aria-describedby={label ? copyId : undefined} disabled={disabled} onClick={onClick}>{body}</AppPressable>
    : <div className={`app-ui ${rowClass}`} style={{ ["--tone" as string]: `var(--color-${TONE_STOP[tone]})` }} data-selected={selected || undefined} aria-disabled={disabled || undefined}>{body}</div>;
}

/**
 * The visibility slot of a list row: what an object's row says about tonight, on a line of its own under the identity, as wide as the row. `label` is the one tag, drawn in
 * the shared pill (Excellent, Good, Fair, Poor, Very poor, Not visible or Too cloudy), `window` is the observer's local viewing
 * window as separate text ("from 21:40" before it starts, "until 04:02" while it is under way) and `note` is an optional short
 * statement such as "Clouds not included". `quiet` is for a state with no verdict yet (Checking visibility, Brightness unknown): the
 * quiet statement pill, with the info mark, whose words wrap. `spoken` is heard in place of the whole slot; the default is the label,
 * the window and the note joined with commas, so a screen reader hears the state and the time once, inside the row's one name.
 * `tone` is optional and tints the tag the way a toned pill is tinted (see AppPill); none by default, the untoned tag. A quiet slot ignores it. The caller supplies the tone from its one mapping, and the word stays the meaning.
 * The words drawn are hidden from assistive technology and one spoken reading replaces them, so the row has one name.
 */
function RowVisibilityTag({ label, window, note, quiet = false, spoken, tone, indented }: RowVisibility & { indented: boolean }) {
  const heard = spoken ?? [label, window, note].filter(Boolean).join(", ");
  return <span className={`app-row-visibility${indented ? " is-indented" : ""}`}><span className="app-row-visibility-words" aria-hidden="true"><AppPill text={label} quiet={quiet} info={quiet} tone={tone} />{window && <span className="app-label-sm">{window}</span>}{note && <span className="app-label-sm">{note}</span>}</span><span className="app-sr-only">{heard}</span></span>;
}

/**
 * A list row that shows and hides its `details` in place, f8 apart: the row, the details while `expanded`, then the optional `note`.
 * The caller owns `expanded`. The whole row is the one control, named "Show {detailsName}" or "Hide {detailsName}"; it keeps the
 * focus when it opens or closes, and the details appear at once, so there is no movement to reduce. `note` is the one statement
 * about the row, usually an info pill that says why a value reads --:--, and it shows closed and open.
 */
export function AppDisclosureRow({ title, subtitle, spokenSubtitle, detailsName, expanded, onExpandedChange, details, note, tone = "deep-space" }: {
  title: string; subtitle?: string; spokenSubtitle?: string; detailsName: string; expanded: boolean; onExpandedChange: (expanded: boolean) => void; details: ReactNode; note?: ReactNode; tone?: Tone;
}) {
  const id = useId();
  return <div className="app-ui app-disclosure">
    <AppListRow title={title} subtitle={subtitle} spokenSubtitle={spokenSubtitle} tone={tone} expanded={expanded} label={`${expanded ? "Hide" : "Show"} ${detailsName}`} detailsId={expanded ? id : undefined} onClick={() => onExpandedChange(!expanded)} />
    {expanded && <div id={id}>{details}</div>}
    {note}
  </div>;
}

export function AppChoiceGroup({ choices, selected, onSelected, scroll = false, tone = "deep-space", label = "Choose one" }: {
  choices: { value: string; label: string }[]; selected?: string; onSelected: (value: string) => void; scroll?: boolean; tone?: Tone; label?: string;
}) {
  return <div className={`app-ui app-choice-group${scroll ? " is-scroll" : ""}`} role="group" aria-label={label}>
    {choices.map((choice) => <AppHitTarget key={choice.value}><AppButton variant="glass" size="sm" tone={tone} selected={choice.value === selected} onClick={() => onSelected(choice.value)}>{choice.label}</AppButton></AppHitTarget>)}
  </div>;
}

export type ReadoutState = "data" | "loading" | "stale" | "unavailable";

/**
 * Readout. `badge` is a compact pill at the end of the head and `bars` (0 to 5) are rating bars in place of the meter track;
 * both show only in the data and stale states, so loading and unavailable show neither.
 * `placeholder` is an opt-in for the unavailable state: with it set (such as "--") the value slot draws that string at the
 * title step, the badge stays, and no detail, meter or bars are drawn. Without it the unavailable look is the word Unavailable and the detail.
 * `onInfo` (with `infoLabel`, its spoken name) is an opt-in info button: an info-circle glyph in place of the badge and an invisible 55 square at the cell's top end as its hit area. It shows in every state except loading.
 * `spokenValue` and `spokenDetail` are heard instead of the words drawn, such as "48 degrees" for "48°". The words here always wrap (Flutter opts in with `wrap`).
 */
export function AppReadout({ label, value, detail, badge, meter, bars, state = "data", placeholder, onInfo, infoLabel, spokenValue, spokenDetail }: { label: string; value?: string; detail?: string; badge?: string; meter?: number; bars?: number; state?: ReadoutState; placeholder?: string; onInfo?: () => void; infoLabel?: string; spokenValue?: string; spokenDetail?: string }) {
  const id = useId();
  const known = state === "data" || state === "stale";
  const dashed = state === "unavailable" && placeholder !== undefined;
  const labelSpan = <span id={id} className="app-label-sm">{label}</span>;
  const info = onInfo !== undefined && state !== "loading";
  const heard = (text: ReactNode, spoken?: string) => spoken ? <><span aria-hidden="true">{text}</span><span className="app-sr-only">{spoken}</span></> : text;
  return <div className="app-ui app-readout-cell" aria-labelledby={id}>
    {info ? <div className="app-readout-head">{labelSpan}<span aria-hidden="true" className="app-readout-info-slot"><Glyph name="info-circle" /></span></div> : (known || dashed) && badge ? <div className="app-readout-head">{labelSpan}<AppPill text={badge} compact /></div> : labelSpan}
    {info && <button type="button" className="app-readout-info" aria-label={infoLabel} onClick={onInfo} />}
    {state === "loading" ? <AppSpinner /> : <span className="app-title">{heard(known ? value : dashed ? placeholder : "Unavailable", spokenValue)}</span>}
    {state !== "loading" && !dashed && (detail || state === "stale") && <span className="app-label-sm">{heard(detail ?? "Stale", spokenDetail)}</span>}
    {known && bars !== undefined ? <AppRatingBars lit={bars} /> : known && meter !== undefined && <div className="app-readout-meter" role="meter" aria-label={label} aria-valuemin={0} aria-valuemax={1} aria-valuenow={Math.max(0, Math.min(1, meter))}><i style={{ width: `${Math.max(0, Math.min(1, meter)) * 100}%` }} /></div>}
  </div>;
}

export function AppReadoutGrid({ children }: { children: ReactNode }) {
  return <div className="app-ui app-readout-grid">{children}</div>;
}

/** One hourly row. `jetStream` is the wind about 10 km up, `--` when absent. `cloudTone`, `jetStreamTone` and `seeingTone` tint those three values (the web names a tone where Flutter passes a colour); absent keeps the text colour. */
export type AppHour = { time: string; cloud: string; temperature: string; wind: string; jetStream?: string; seeing: string; cloudTone?: Tone; jetStreamTone?: Tone; seeingTone?: Tone; now?: boolean };

const tint = (tone?: Tone) => tone ? { className: "is-tinted", style: { ["--tone" as string]: `var(--color-${TONE_STOP[tone]})` } } : {};

export function AppHourlyList({ title, note, hours }: { title: string; note?: string; hours: AppHour[] }) {
  return <div className="app-ui app-hourly-list"><div className="app-hourly-head"><AppSectionHeader label={title} />{note && <p className="app-label-sm">{note}</p>}</div>
    <table aria-label={title}><thead><tr>{["Time", "Cloud", "Temp.", "Wind", "Jet stream", "Seeing"].map((label) => <th key={label} scope="col">{label}</th>)}</tr></thead><tbody>
      {hours.length ? hours.map((hour, index) => <tr key={`${hour.time}-${index}`} aria-current={hour.now ? "time" : undefined}><th scope="row">{hour.time}</th><td {...tint(hour.cloudTone)}>{hour.cloud}</td><td>{hour.temperature}</td><td>{hour.wind}</td><td {...tint(hour.jetStreamTone)}>{hour.jetStream ?? "--"}</td><td {...tint(hour.seeingTone)}>{hour.seeing}</td></tr>) : <tr><td colSpan={6}>No hourly forecast</td></tr>}
    </tbody></table>
  </div>;
}
