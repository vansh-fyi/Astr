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

export function AppSectionHeader({ label, trailing }: { label: string; trailing?: ReactNode }) {
  return <div className="app-section-header"><h4>{label}</h4>{trailing}</div>;
}

/**
 * List row. A selected row is marked by the tone edge and wash and reported as selected (aria-pressed); `selectedLabel` is an optional pill, none by default.
 * The subtitle shows up to `subtitleMaxLines` lines, two by default; null shows every line, for a sentence that must never be cut at large text.
 */
export function AppListRow({ title, subtitle, subtitleMaxLines = 2, glyph, trailing, selected, selectedLabel, disabled, tone = "deep-space", onClick }: {
  title: string; subtitle?: string; subtitleMaxLines?: number | null; glyph?: GlyphName; trailing?: ReactNode; selected?: boolean; selectedLabel?: string; disabled?: boolean; tone?: Tone; onClick?: () => void;
}) {
  const subtitleClass = subtitleMaxLines === null ? "app-label-sm is-full" : "app-label-sm";
  const subtitleStyle = subtitleMaxLines !== null && subtitleMaxLines !== 2 ? { ["--subtitle-lines" as string]: subtitleMaxLines } : undefined;
  const body = <>{glyph && <span className="app-row-mark"><Glyph name={glyph} /></span>}<span className="app-row-copy"><span className="app-heading">{title}</span>{subtitle && <span className={subtitleClass} style={subtitleStyle}>{subtitle}</span>}</span>{(trailing || (selected && selectedLabel)) && <span className="app-row-end">{trailing}{selected && selectedLabel && <AppPill text={selectedLabel} />}</span>}</>;
  return onClick
    ? <AppPressable className="app-list-row" tone={tone} aria-pressed={selected} disabled={disabled} onClick={onClick}>{body}</AppPressable>
    : <div className="app-ui app-list-row" style={{ ["--tone" as string]: `var(--color-${TONE_STOP[tone]})` }} data-selected={selected || undefined} aria-disabled={disabled || undefined}>{body}</div>;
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
 */
export function AppReadout({ label, value, detail, badge, meter, bars, state = "data", placeholder, onInfo, infoLabel }: { label: string; value?: string; detail?: string; badge?: string; meter?: number; bars?: number; state?: ReadoutState; placeholder?: string; onInfo?: () => void; infoLabel?: string }) {
  const id = useId();
  const known = state === "data" || state === "stale";
  const dashed = state === "unavailable" && placeholder !== undefined;
  const labelSpan = <span id={id} className="app-label-sm">{label}</span>;
  const info = onInfo !== undefined && state !== "loading";
  return <div className="app-ui app-readout-cell" aria-labelledby={id}>
    {info ? <div className="app-readout-head">{labelSpan}<span aria-hidden="true" className="app-readout-info-slot"><Glyph name="info-circle" /></span></div> : (known || dashed) && badge ? <div className="app-readout-head">{labelSpan}<AppPill text={badge} compact /></div> : labelSpan}
    {info && <button type="button" className="app-readout-info" aria-label={infoLabel} onClick={onInfo} />}
    {state === "loading" ? <AppSpinner /> : <span className="app-title">{known ? value : dashed ? placeholder : "Unavailable"}</span>}
    {state !== "loading" && !dashed && (detail || state === "stale") && <span className="app-label-sm">{detail ?? "Stale"}</span>}
    {known && bars !== undefined ? <AppRatingBars lit={bars} /> : known && meter !== undefined && <div className="app-readout-meter" role="meter" aria-label={label} aria-valuemin={0} aria-valuemax={1} aria-valuenow={Math.max(0, Math.min(1, meter))}><i style={{ width: `${Math.max(0, Math.min(1, meter)) * 100}%` }} /></div>}
  </div>;
}

export function AppReadoutGrid({ children }: { children: ReactNode }) {
  return <div className="app-ui app-readout-grid">{children}</div>;
}

/** One hourly row. `cloudTone` and `seeingTone` tint those two values (the web names a tone where Flutter passes a colour); absent keeps the text colour. */
export type AppHour = { time: string; cloud: string; temperature: string; wind: string; seeing: string; cloudTone?: Tone; seeingTone?: Tone; now?: boolean };

const tint = (tone?: Tone) => tone ? { className: "is-tinted", style: { ["--tone" as string]: `var(--color-${TONE_STOP[tone]})` } } : {};

export function AppHourlyList({ title, note, hours }: { title: string; note?: string; hours: AppHour[] }) {
  return <div className="app-ui app-hourly-list"><div className="app-hourly-head"><AppSectionHeader label={title} />{note && <p className="app-label-sm">{note}</p>}</div>
    <table aria-label={title}><thead><tr>{["Time", "Cloud", "Temp.", "Wind", "Seeing"].map((label) => <th key={label} scope="col">{label}</th>)}</tr></thead><tbody>
      {hours.length ? hours.map((hour, index) => <tr key={`${hour.time}-${index}`} aria-current={hour.now ? "time" : undefined}><th scope="row">{hour.time}</th><td {...tint(hour.cloudTone)}>{hour.cloud}</td><td>{hour.temperature}</td><td>{hour.wind}</td><td {...tint(hour.seeingTone)}>{hour.seeing}</td></tr>) : <tr><td colSpan={5}>No hourly forecast</td></tr>}
    </tbody></table>
  </div>;
}
