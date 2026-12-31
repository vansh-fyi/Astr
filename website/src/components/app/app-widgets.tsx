"use client";

import { Fragment, useEffect, useId, useRef, useState, useSyncExternalStore, type ReactNode } from "react";
import "./app-ui.css";
import { AppButton, AppIconTile, Glyph, type GlyphName } from "./app-icons";
import { AppSpinner, AppPill, AppRatingBars } from "./app-foundations";
import { AppBusyAction, AppStatus } from "./app-feedback";
import { TIME, type PillTone } from "./tokens";

/** The dark app surface that every widget sits on. */
export function AppStage({ children, column }: { children: ReactNode; column?: boolean }) {
  return <div className={`app-ui app-stage${column ? " is-column" : ""}`}>{children}</div>;
}

/** The one place the air-quality standard is named (D-01); the badge, the cells and the docs read it from here. */
export const AQI_STANDARD = "US AQI";

/** The six US AQI categories (AirNow bands), in order. `AstrAqiCategory` is the Flutter twin. */
export type AqiCategoryKey = "good" | "moderate" | "sensitive" | "unhealthy" | "veryUnhealthy" | "hazardous";

/**
 * The one owner of the US AQI band table, its labels and its tones (AirNow, 2024 breakpoints): Good 0 to 50, Moderate
 * 51 to 100, Unhealthy for Sensitive Groups 101 to 150, Unhealthy 151 to 200, Very Unhealthy 201 to 300, Hazardous 301
 * and above. A value below 0 is Good. The tone is supplementary: the number, the named standard and (spoken) the
 * category carry the meaning, so the tint survives the red overlay.
 */
export function aqiCategory(value: number): { key: AqiCategoryKey; label: string; tone: PillTone } {
  const v = Math.round(value);
  if (v <= 50) return { key: "good", label: "Good", tone: "aurora-green" };
  if (v <= 100) return { key: "moderate", label: "Moderate", tone: "sodium-airglow" };
  if (v <= 150) return { key: "sensitive", label: "Unhealthy for Sensitive Groups", tone: "sodium-airglow" };
  if (v <= 200) return { key: "unhealthy", label: "Unhealthy", tone: "oxygen-airglow" };
  if (v <= 300) return { key: "veryUnhealthy", label: "Very Unhealthy", tone: "oxygen-airglow" };
  return { key: "hazardous", label: "Hazardous", tone: "oxygen-airglow" };
}

/**
 * The AQI foot of the cloud bar (`AstrCloudAqi`). It follows its own state, independent of the cloud bar's: `data` and
 * `stale` need a `value`; `loading` and `unavailable` ignore it.
 */
export type AppCloudAqi = {
  state: AppDataState;
  /** US AQI, 0 to 500. Required for data and stale. */
  value?: number;
  /** The one info pill under the badge (stale or unavailable). None when absent. */
  note?: string;
  /** The tiny Retry icon beside the note, only for a recoverable failure. */
  onRetry?: () => void;
  /** The Retry is running: the foot draws exactly its loading form, with no note and no Retry. */
  retryBusy?: boolean;
};

/** Row 1 is the badge, row 2 the note and its Retry. The badge never wraps; the note wraps and grows. */
function AppCloudAqiFoot({ aqi }: { aqi: AppCloudAqi }) {
  const noteId = useId();
  // A running Retry is the loading form, exactly: no second busy look.
  const loading = aqi.state === "loading" || aqi.retryBusy === true;
  const known = !loading && (aqi.state === "data" || aqi.state === "stale") && aqi.value !== undefined;
  const category = known ? aqiCategory(aqi.value!) : undefined;
  const shownNote = !loading ? aqi.note : undefined;
  return (
    <div className="app-cloudbar-aqi">
      <div className="app-cloudbar-aqi-badge">
        {loading ? (
          <span className="app-cloudbar-aqi-loading" role="status" aria-label={`${AQI_STANDARD} loading`}>
            <span aria-hidden="true"><AppPill text={AQI_STANDARD} quiet /></span>
            <span aria-hidden="true"><AppSpinner /></span>
          </span>
        ) : category ? (
          <AppPill text={`${AQI_STANDARD} ${Math.round(aqi.value!)}`} tone={category.tone} spoken={`${AQI_STANDARD} ${Math.round(aqi.value!)}, ${category.label}`} />
        ) : (
          <AppPill text={`${AQI_STANDARD} --`} quiet spoken={`${AQI_STANDARD} unavailable`} />
        )}
      </div>
      {shownNote && (
        <div className="app-cloudbar-aqi-note">
          <AppPill id={noteId} text={shownNote} quiet info />
          {aqi.onRetry && <AppBusyAction label="Retry" icon="replay" onClick={aqi.onRetry} describedBy={noteId} />}
        </div>
      )}
    </div>
  );
}

/**
 * CloudBar from cloud_bar.dart: label, percentage, and an 8 dp track with the glowing fill.
 * In the error state Retry is drawn only when `onRetry` is supplied: without a callback the message stands alone.
 * `aqi` adds the air-quality foot under the track, leading-aligned, in its own states; without it the bar is unchanged.
 */
export function AppCloudBar({ value, state = "data", message, onRetry, compact = false, aqi, onClick }: {
  value: number | null;
  state?: "data" | "loading" | "error";
  message?: string;
  onRetry?: () => void;
  /** The short form for a narrow column (a proposal, mirrored in Flutter as `AstrCloudBar` compact): the error says just "Unavailable" and Retry is the icon tile, so the group fits beside the label. */
  compact?: boolean;
  /** The US AQI foot (`AstrCloudAqi`). It reads the same in every cloud state; the cloud percentage and track keep their meaning. */
  aqi?: AppCloudAqi;
  /** Makes the whole bar pressable, with its pressed state. A Retry keeps its own press. */
  onClick?: () => void;
}) {
  const labelId = useId();
  return (
    <div className={`app-ui app-cloudbar${compact ? " is-compact" : ""}${onClick ? " is-pressable" : ""}`}>
      {onClick && <CardPress labelledBy={labelId} onClick={onClick} />}
      <div className="app-cloudbar-head">
        <span id={labelId} className="app-label-md">Cloud Cover</span>
        {state === "loading" || (state === "data" && value === null) ? <AppSpinner /> : state === "error" ? (
          <span className="app-cloudbar-problem">
            <span className="app-cloudbar-message"><Glyph name="info-circle" /><span className="app-cloudbar-error">{compact ? "Unavailable" : message ?? "Weather unavailable"}</span></span>
            {onRetry && (compact
              ? <AppIconTile glyph="replay" size="sm" label="Retry" onClick={onRetry} />
              : <button type="button" className="app-cloudbar-retry" onClick={onRetry}>Retry</button>)}
          </span>
        ) : <span className="app-label-md">{Math.round(value!)}%</span>}
      </div>
      <div className={`app-cloudbar-track${state === "error" ? " is-unavailable" : ""}`}>
        {state === "data" && value !== null && <div className="app-cloudbar-fill" style={{ width: `${Math.min(100, Math.max(0, value))}%` }} />}
      </div>
      {aqi && <AppCloudAqiFoot aqi={aqi} />}
    </div>
  );
}

/**
 * The press of a whole card or panel (`.is-pressable`): one button over the card, named by the card's own label, so a Retry inside stays
 * its own control. A card never glows: a press squeezes it and lights its edge in the accent.
 */
function CardPress({ labelledBy, onClick }: { labelledBy: string; onClick: () => void }) {
  return <button type="button" className="app-card-press" aria-labelledby={labelledBy} onClick={onClick} />;
}

/** Sky type label as the visibility card words it. */
export const skyLabel = (zone: number): string =>
  zone <= 2 ? "Dark Sky" : zone <= 4 ? "Rural Sky" : zone <= 6 ? "Suburban Sky" : "Urban Sky";

/** Lit bars on the rating row: zone 1 lights five, zone 9 lights one (visibility_mini_card.dart). */
export const activeBars = (zone: number): number => Math.min(5, Math.max(0, 5 - Math.floor((zone - 1) / 2)));

/**
 * What a card can show. Stale data is shown with its age; loading and unavailable never show a value.
 * Offline and stale are normal states, not errors.
 */
export type AppDataState = "data" | "stale" | "loading" | "unavailable";

/** VisibilityMiniCard: a card 144 by 165 alone (165 at least, as tall as its words need) with the zone pill, sky label, SQM figure and rating bars. */
export function AppVisibilityCard({
  zone,
  mpsas,
  state = "data",
  note,
  onClick,
}: {
  zone: number;
  mpsas: number;
  state?: AppDataState;
  /** Stale: the age, such as "Updated 3 days ago". Unavailable: the reason, such as "Offline". */
  note?: string;
  /** Makes the whole card pressable, with its pressed state. */
  onClick?: () => void;
}) {
  const labelId = useId();
  const known = state === "data" || state === "stale";
  const bars = known ? activeBars(zone) : 0;
  return (
    <div className={`app-ui app-card is-mini${onClick ? " is-pressable" : ""}`}>
      {onClick && <CardPress labelledBy={labelId} onClick={onClick} />}
      <div className="app-card-head">
        <span id={labelId} className="app-label-sm">VISIBILITY</span>
        {state === "loading" ? (
          <AppSpinner />
        ) : (
          <AppPill text={known ? `Zone ${zone}` : "No data"} quiet={!known} />
        )}
      </div>
      <div className="app-vis-body">
        {known ? (
          <>
            <span className="app-title app-vis-label">{skyLabel(zone)}</span>
            <span className="app-label-sm">{mpsas.toFixed(2)} MPSAS</span>
            {state === "stale" && <span className="app-label-sm">{note ?? "Stale"}</span>}
          </>
        ) : state === "unavailable" ? (
          <>
            <span className="app-title app-vis-label">Unavailable</span>
            <span className="app-label-sm">{note ?? "No zone data"}</span>
          </>
        ) : null}
      </div>
      <AppRatingBars lit={bars} />
    </div>
  );
}

/** What the sky hero can show. No night means the Sun never reaches -18 degrees: there is no verdict. */
export type AppHeroState = "data" | "loading" | "unavailable" | "no-night";

/**
 * The home hero: the night's sky state and what limits it. Every value arrives as words, so a screen supplies the
 * labels and the hero only lays them out.
 */
export function AppSkyHero({
  state = "data",
  title,
  cause,
  bestTime,
  note,
  notes = [],
  onRetry,
  retryBusy = false,
  retryLabel = "Retry",
}: {
  state?: AppHeroState;
  /** The night state, such as "Starry skies". */
  title?: string;
  /** What limits the sky, such as "Limited by cloud". */
  cause?: string;
  /** Data: the best window as one line, such as "Best time: 21:00 - 02:00", in the observed place's local time. Set one type step below the cause (step -1, muted). Hidden when absent. */
  bestTime?: string;
  /** Data: a material context disclosure, never a routine age. Unavailable: the reason. */
  note?: string;
  /** Unavailable: one line per limitation, each kept beside the verdict it withholds. Data: one plain line each after Best time and the note, such as "Haze unavailable, assuming clear air": words only, never an icon, pill or Retry, and the hero never waits on it. */
  notes?: string[];
  /** Unavailable: Retry, only when retrying can help. */
  onRetry?: () => void;
  /** The Retry is running: the hero draws its Loading variant until the answer arrives. */
  retryBusy?: boolean;
  retryLabel?: string;
}) {
  // A running Retry is the Loading variant, exactly: no second busy look.
  if (state === "loading" || (state === "unavailable" && retryBusy)) {
    return (
      <div className="app-ui app-hero">
        <AppSpinner />
        <span className="app-hero-cause">Reading the sky</span>
      </div>
    );
  }
  const heading = state === "no-night" ? "No astronomical night" : state === "unavailable" ? "No verdict" : title;
  const why =
    state === "no-night"
      ? ["The Sun stays above \u221218\u00b0 all night"]
      : state === "unavailable"
        ? [...(note ? [note] : []), ...notes].concat(note || notes.length ? [] : ["Sky data is missing"])
        : cause ? [cause] : [];
  // A routine refresh changes nothing here: no stale badge or Updating label.
  return (
    <div className="app-ui app-hero">
      <span className="app-hero-title">{heading}</span>
      {why.map((line) => <span key={line} className="app-hero-cause">{line}</span>)}
      {state === "data" && bestTime && <span className="app-hero-best">{bestTime}</span>}
      {state === "data" && note && <span className="app-label-sm">{note}</span>}
      {state === "data" && notes.map((line) => <span key={line} className="app-label-sm">{line}</span>)}
      {state === "unavailable" && onRetry && <AppBusyAction label={retryLabel} onClick={onRetry} />}
    </div>
  );
}

/**
 * The region the hero sits in on Home: at least the golden minor share of the scrolling viewport (layout.mdx, the
 * golden section: 38.2 percent), the hero centred in it and the cards in the rest. The share follows the height of
 * the frame it is placed in, so a screen gives it the measured viewport. The gap under it is 8 (spacing.mdx rule 6).
 */
export function AppHeroRegion({ children }: { children: ReactNode }) {
  return <div className="app-ui app-hero-region">{children}</div>;
}

/**
 * A frame for a docs example with a fixed measure: a width no wider than --container-f233 shows the wrapped case of a
 * component, a height of --container-f610 gives a hero region something to take its share of. Docs only.
 */
export function AppFrame({ width, height, children }: { width?: "f233"; height?: "f610"; children: ReactNode }) {
  const classes = ["app-ui", "app-frame", width && `is-w${width.slice(1)}`, height && `is-h${height.slice(1)}`].filter(Boolean).join(" ");
  return <div className={classes}>{children}</div>;
}

/** The error bar with a working Retry in a narrow column (--container-f233), so the wrapped case is visible in the docs. */
export function AppCloudBarNarrow() {
  return (
    <AppFrame width="f233">
      <AppCloudBar value={null} state="error" onRetry={() => undefined} compact />
    </AppFrame>
  );
}

/**
 * Docs only: the cloud bar with a recoverable air-quality failure and a Retry that works. Pressed, the foot is exactly
 * its loading form (no note, no Retry) for TIME.f144, a stand-in for the answer, then the failure returns and it can be
 * pressed again. `narrow` puts it in a column no wider than --container-f233.
 */
export function AppCloudAqiRetryExample({ narrow = false }: { narrow?: boolean }) {
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    if (!busy) return;
    const reply = window.setTimeout(() => setBusy(false), TIME.f144);
    return () => window.clearTimeout(reply);
  }, [busy]);
  const bar = <AppCloudBar value={45} aqi={{ state: "unavailable", note: "Air quality unavailable", onRetry: () => setBusy(true), retryBusy: busy }} />;
  return narrow ? <AppFrame width="f233">{bar}</AppFrame> : bar;
}

/** The moon artwork and label for a phase angle, with the app's bands (moon_mini_card.dart). */
export function moonPhase(angle: number): { asset: string; label: string } {
  const a = ((angle % 360) + 360) % 360;
  if (a >= 355 || a <= 5) return { asset: "moon_new", label: "New Moon" };
  if (a < 85) return { asset: "moon_waxing_crescent", label: "Waxing Crescent" };
  if (a <= 95) return { asset: "moon_first_quarter", label: "First Quarter" };
  if (a < 175) return { asset: "moon_waxing_gibbous", label: "Waxing Gibbous" };
  if (a <= 185) return { asset: "moon_full", label: "Full Moon" };
  if (a < 265) return { asset: "moon_waning_gibbous", label: "Waning Gibbous" };
  if (a <= 275) return { asset: "moon_last_quarter", label: "Last Quarter" };
  return { asset: "moon_waning_crescent", label: "Waning Crescent" };
}

/**
 * MoonMiniCard: the painted moon, illumination and phase name. Loading and unavailable never draw the calculated moon.
 * Loading keeps the spinner and draws the waning crescent in the moon's place, decorative, its opacity pulsing between
 * Mag 3 and Mag 1 on the orbit in-out curve over f144 each way (still at Mag 2 under reduced motion), with "Loading…"
 * on the phase name's line in its style; the spinner alone announces loading, so the words are hidden from it. Unavailable shows
 * `--%` for the lit share, the new moon at Mag 2 (the dimmed, disabled role) in the moon's place, and in place of the
 * phase name one quiet info pill with short words ("Not available", "Not supported") whose spoken form keeps the full
 * meaning. A Retry for a recoverable failure (`onRetry`) sits on the dimmed moon, described by the pill. While it runs
 * (`retryBusy`) the card is exactly its Loading variant, until the answer arrives.
 */
export function AppMoonCard({
  angle,
  illumination,
  note = "Not available",
  spoken = "Moon phase not available",
  onRetry,
  retryBusy = false,
  state: requested = "data",
  onClick,
}: {
  angle: number;
  illumination?: number;
  state?: Exclude<AppDataState, "stale">;
  /** Unavailable: the pill's short words, "Not available" or "Not supported". */
  note?: string;
  /** Unavailable: what assistive technology reads for the pill, such as "Moon phase not supported for this date". */
  spoken?: string;
  /** Retry on the dimmed moon, only for a recoverable failure: never for an unsupported date. Shown only when unavailable. */
  onRetry?: () => void;
  /** The Retry is running: the card draws its Loading variant until the answer arrives. */
  retryBusy?: boolean;
  /** Makes the whole card pressable, with its pressed state. A Retry keeps its own press. */
  onClick?: () => void;
}) {
  const labelId = useId();
  // A running Retry is the Loading variant, exactly: no second busy look.
  const state = requested === "unavailable" && retryBusy ? "loading" : requested;
  const noteId = useId();
  const { asset, label } = moonPhase(angle);
  const lit = Math.round((illumination ?? (1 - Math.cos((angle * Math.PI) / 180)) / 2) * 100);
  return (
    <div className={`app-ui app-card is-mini${onClick ? " is-pressable" : ""}`}>
      {onClick && <CardPress labelledBy={labelId} onClick={onClick} />}
      <div className="app-card-head">
        <span id={labelId} className="app-label-sm">MOON</span>
        {state === "loading" ? (
          <AppSpinner />
        ) : state === "data" ? (
          <span className="app-label-sm" style={{ color: "var(--c-text)" }}>{lit}%</span>
        ) : (
          <span className="app-label-sm" style={{ color: "var(--c-text)" }} role="img" aria-label="Illumination unavailable">--%</span>
        )}
      </div>
      <div className="app-moon-body">
        {state === "data" ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img className="app-moon-img" src={`/app/${asset}.webp`} alt={label} />
        ) : state === "loading" ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img className="app-moon-img is-pulse" src="/app/moon_waning_crescent.webp" alt="" />
        ) : (
          <>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img className="app-moon-img is-dim" src="/app/moon_new.webp" alt="" />
            {onRetry && <AppBusyAction label="Retry" icon="replay" onClick={onRetry} describedBy={noteId} />}
          </>
        )}
      </div>
      {/* The name's line in every state, so the stand-in moons sit exactly where the moon does: the pill is centred on that line. */}
      {/* Loading says Loading… on the name's line; the spinner announces it, so the words are hidden from assistive technology. */}
      <span className={state === "unavailable" ? "app-label-md app-moon-name is-note" : "app-label-md app-moon-name"} aria-hidden={state === "loading" || undefined}>
        {state === "data" ? label : state === "loading" ? "Loading…" : "\u00a0"}
        {state === "unavailable" && <AppPill id={noteId} text={note} spoken={spoken} quiet info />}
      </span>
    </div>
  );
}

/**
 * Two mini cards sharing a row, as on Home: equal halves of the free width, 13 apart, up to 377, at least 165 tall and equally
 * high. Each card is at least 144 wide: when two and the 13 between do not fit, the second stands under the first, each the full
 * width of the pair and as tall as its words need.
 */
export function AppCardPair({ children }: { children: ReactNode }) {
  return <div className="app-ui app-card-pair">{children}</div>;
}

/** What a rise or set cell can show. Times are calculated, so there is no stale state. */
export type AppTimeCellState = "data" | "loading" | "unavailable";

/**
 * What one rise or set cell says (`AstrTimeValue`): the event's time in the place's time zone, or no time. A value
 * without a time shows `--:--` and nothing else. `spoken` is what a screen reader hears in its place, such as "No set
 * today" or "Stays above the horizon" for a confirmed answer; Unavailable when it is not given. The card's `timesNote`
 * says why in words, under the cells, never in them.
 */
export type AppTimeValue = { time?: string; spoken?: string };

/**
 * One rise or set cell: a small label over the local time, or `--:--` when there is no time. Nothing else goes in the
 * cell: a confirmed answer such as "No set today" and an unavailable time both show `--:--`, and the content around
 * the cell (the conditions card's `timesNote`) says which in words. A screen reader hears `spoken` for `--:--`, or
 * Unavailable. Loading shows the shared spinner, so no previous time is carried over. The unavailable state says
 * Unavailable, for a screen that has no note under its cells. The cell is a group named by its label, so a screen
 * reader reads the event with its outcome.
 */
export function AppTimeCell({ label, time, spoken, state = "data" }: { label: string; time?: string; spoken?: string; state?: AppTimeCellState }) {
  const id = useId();
  return (
    <div className="app-cell" role="group" aria-labelledby={id}>
      <span id={id} className="app-label-sm">{label}</span>
      {state === "loading" ? (
        <AppSpinner />
      ) : state === "unavailable" ? (
        <span className="app-label-sm">Unavailable</span>
      ) : time ? (
        <span className="app-label-md">{time}</span>
      ) : (
        <span className="app-label-md" role="img" aria-label={spoken ?? "Unavailable"}>--:--</span>
      )}
    </div>
  );
}

/** The sample day the preview shows: four certified times. */
const SAMPLE_TIMES = { sunrise: { time: "06:12" }, sunset: { time: "18:47" }, moonrise: { time: "21:30" }, moonset: { time: "08:02" } };

/** The four rise and set cells' values, by event. */
export type AppEventTimesValues = { sunrise?: AppTimeValue; sunset?: AppTimeValue; moonrise?: AppTimeValue; moonset?: AppTimeValue };

/** One labelled cell (`AstrEventTime`) for a row of other events, such as an object's RISES and SETS. */
export type AppEventTime = { label: string; value?: AppTimeValue };

/**
 * EventTimes (`AstrEventTimes`): the four rise and set cells, always there, and under them, when a cell has no time,
 * one quiet info pill that says which and why, with a Retry beside it only for a recoverable failure. The conditions
 * card draws its times with it, and a sheet that lists the day's rise and set times (the celestial detail sheet) uses
 * it alone under its section header. `events` draws other cells in their place, in order, with the same rules: the
 * object detail screen shows an object's RISES and SETS this way. Each cell takes its own value, so a known time stays
 * beside an absent, pending or unavailable sibling. Loading shows the shared spinner in every cell and no note. The
 * cells are described by the pill, and so is the Retry. The pill and the Retry are centred together, 13 apart, and the
 * Retry wraps under the pill when the two do not fit on one line. The four cells share one row; when a quarter of the row
 * cannot hold the label MOONRISE on one line they stand in two rows of two (the `.app-event-times` container rule), in the
 * same order. A row of two cells never changes form.
 */
export function AppEventTimes({
  times = SAMPLE_TIMES,
  events,
  state = "data",
  note,
  onRetry,
  retryBusy = false,
}: {
  times?: AppEventTimesValues;
  /** Other cells in place of the day's four, in order, such as an object's RISES and SETS. Each is still a time or `--:--`. */
  events?: AppEventTime[];
  /** All four cells at once: loading while the day's times are calculated. Data shows each cell's value. */
  state?: "data" | "loading";
  /** One plain line under the cells on why cells have no time, such as "Sunset unavailable today · The Moon doesn't set today". */
  note?: string;
  /** Retry beside the note, only for a recoverable failure: never for an unsupported date, a height requirement or a deterministic indeterminate slot. */
  onRetry?: () => void;
  /** The Retry is running: the cells draw their Loading variant (the spinner in every cell, no note) until the answer arrives. */
  retryBusy?: boolean;
}) {
  const noteId = useId();
  // A running Retry is the Loading variant, exactly: no second busy look.
  const drawn = retryBusy ? "loading" : state;
  const shown = drawn === "data" && note ? note : undefined;
  const cell = (label: string, value?: AppTimeValue) =>
    drawn === "data"
      ? <AppTimeCell label={label} {...value} />
      : <AppTimeCell label={label} state={drawn} />;
  return (
    <div className="app-event-times">
      <div className="app-cells" aria-describedby={shown ? noteId : undefined}>
        {events
          ? events.map((e) => <Fragment key={e.label}>{cell(e.label, e.value)}</Fragment>)
          : <>
              {cell("SUNRISE", times.sunrise)}
              {cell("SUNSET", times.sunset)}
              {cell("MOONRISE", times.moonrise)}
              {cell("MOONSET", times.moonset)}
            </>}
      </div>
      {shown && (
        <div className="app-times-note">
          <AppPill id={noteId} text={shown} quiet info />
          {onRetry && <AppBusyAction label="Retry" icon="replay" onClick={onRetry} describedBy={noteId} />}
        </div>
      )}
    </div>
  );
}

/**
 * ConditionsCard: headline, the Explore button, the cloud bar and the four time cells. The four cells are always
 * there. Each takes its own value, so a known time stays beside an absent, pending or unavailable sibling; a cell with
 * no time shows `--:--`, and `timesNote` says which and why in one quiet info pill under the cells, such as "Sunset
 * unavailable today · The Moon doesn't set today" or "Rise and set times unavailable today". A Retry for a recoverable
 * failure (`onTimesRetry`) goes beside that pill, never in a cell, and wraps under it when the two do not fit on one
 * line. While it runs (`timesRetryBusy`) the times are exactly their Loading variant (the spinner in every cell, no
 * note, no Retry); the answer replaces them quietly. The cells, note and Retry are `AppEventTimes`.
 */
export function AppConditionsCard({
  title = "Today",
  subtitle = "8 dark hours, moon down",
  cloud = 12,
  cloudState = "data",
  cloudMessage,
  onCloudRetry,
  onCloudClick,
  aqi,
  times = SAMPLE_TIMES,
  timesState = "data",
  timesNote,
  onTimesRetry,
  timesRetryBusy = false,
}: {
  title?: string;
  subtitle?: string;
  cloud?: number | null;
  cloudState?: "data" | "loading" | "error";
  cloudMessage?: string;
  onCloudRetry?: () => void;
  /** Makes the cloud bar pressable, with its pressed state. */
  onCloudClick?: () => void;
  /** The US AQI foot, passed to the cloud bar as is (`AstrCloudAqi`). Null or absent draws none. */
  aqi?: AppCloudAqi;
  times?: AppEventTimesValues;
  /** All four cells at once: loading while the day's times are calculated. Data shows each cell's value. */
  timesState?: "data" | "loading";
  /** One plain line under the cells on why cells have no time, such as "Sunset unavailable today · The Moon doesn't set today". */
  timesNote?: string;
  /** Retry beside the note, only for a recoverable failure: never for an unsupported date, a height requirement or a deterministic indeterminate slot. */
  onTimesRetry?: () => void;
  /** The Retry is running: the times draw their Loading variant until the answer arrives. */
  timesRetryBusy?: boolean;
}) {
  return (
    <div className="app-ui app-card is-conditions">
      <div className="app-card-head">
        <div>
          <div className="app-heading">{title}</div>
          <div className="app-label-sm">{subtitle}</div>
        </div>
        <AppButton size="sm">Explore</AppButton>
      </div>
      <AppCloudBar value={cloud} state={cloudState} message={cloudMessage} onRetry={onCloudRetry} aqi={aqi} onClick={onCloudClick} />
      <AppEventTimes times={times} state={timesState} note={timesNote} onRetry={onTimesRetry} retryBusy={timesRetryBusy} />
    </div>
  );
}

/** What the highlights feed can show. No night: the Sun never gets 6° below the horizon, so nothing is ranked. */
export type AppHighlightsState = "data" | "loading" | "empty" | "unavailable" | "no-night";

/** One highlight: the glyph for its tile, its name and one line on when and how high it is. */
export type AppHighlightItem = { glyph: GlyphName; name: string; detail: string };

/** The note each state shows when it has no rows; `note` overrides it. */
export function highlightsNote(state: AppHighlightsState): string {
  switch (state) {
    case "empty": return "Nothing bright clears 10° after dark tonight";
    case "unavailable": return "Positions unavailable";
    case "no-night": return "The sky does not get dark enough tonight";
    default: return "";
  }
}

/** The Highlights feed (retained; no screen uses it now): tonight's brightest objects, at most three. Each row's tile opens the object. */
export function AppHighlights({
  state = "data",
  window,
  items = [],
  note,
}: {
  state?: AppHighlightsState;
  /** Tonight's dark span in local time, such as "18:40 – 05:30". */
  window?: string;
  items?: AppHighlightItem[];
  /** Replaces the state's own note when there are no rows. */
  note?: string;
}) {
  const rows = state === "data" ? items.slice(0, 3) : [];
  const shown: AppHighlightsState = state === "data" && rows.length === 0 ? "empty" : state;
  return (
    <div className="app-ui app-card is-highlights">
      <div className="app-card-head">
        <span className="app-label-sm">TONIGHT&apos;S HIGHLIGHTS</span>
        {shown === "loading" ? (
          <AppSpinner />
        ) : shown === "data" && window ? (
          <span className="app-label-sm">{window}</span>
        ) : null}
      </div>
      {rows.length > 0 ? (
        <ul className="app-highlights-list">
          {rows.map((item) => (
            <li key={item.name} className="app-highlight">
              <AppIconTile glyph={item.glyph} label={item.name} />
              <div className="app-highlight-text">
                <span className="app-heading">{item.name}</span>
                <span className="app-label-sm">{item.detail}</span>
              </div>
            </li>
          ))}
        </ul>
      ) : shown !== "loading" ? (
        <p className="app-label-sm app-highlights-note">{note ?? highlightsNote(shown)}</p>
      ) : null}
    </div>
  );
}

export type SkyStateKey = "milkyWayVisible" | "starrySkies" | "planetsVisible" | "fewStars" | "cloudy" | "tooMuchLight";

export const SKY_STATE_ASSETS: Record<SkyStateKey, { image: string; label: string }> = {
  milkyWayVisible: { image: "milky_way", label: "Milky Way visible" },
  starrySkies: { image: "starry_sky", label: "Starry skies" },
  planetsVisible: { image: "planets", label: "Planets visible" },
  fewStars: { image: "few_stars", label: "Few stars" },
  cloudy: { image: "cloudy", label: "Cloudy" },
  tooMuchLight: { image: "excessive_light_pollution", label: "Too much light" },
};

/** SkyStateBackground: the illustrated sky at magnitude five (10 percent) under a wash of deep space 200 at magnitude four, with its state name. */
export function AppSkyState({ state, note }: { state: SkyStateKey; note?: string }) {
  const { image, label } = SKY_STATE_ASSETS[state];
  return (
    <div className="app-ui app-state">
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={`/app/${image}.jpg`} alt="" />
      <div>
        <div className="app-heading">{label}</div>
        {note && <div className="app-label-sm">{note}</div>}
      </div>
    </div>
  );
}

/** Operating-system reduced motion, read without an effect so the first render is already right. */
function useReducedMotion() {
  return useSyncExternalStore(
    (notify) => {
      const query = window.matchMedia("(prefers-reduced-motion: reduce)");
      query.addEventListener("change", notify);
      return () => query.removeEventListener("change", notify);
    },
    () => window.matchMedia("(prefers-reduced-motion: reduce)").matches,
    () => false,
  );
}

/**
 * The introduction ends when the finished brand has held for f55 after the ring: logo fade and dip (f55 + f21), then the
 * release and the ring (f89), then the hold (f55) = 1752 ms. The exit fade is f55. Both are built from the ladder.
 */
const STARTUP_SEQUENCE_MS = TIME.f55 + TIME.f21 + TIME.f89 + TIME.f55;
const STARTUP_EXIT_MS = TIME.f55;

/**
 * Startup (`AstrStartup`): the Astr mark with no container, the ring and the wordmark at type step two, over the Moffat
 * glow in deep space nine hundred on the space grey nine hundred fifty ground. The logo fades in, dips to the golden minor
 * of its size and springs back while a ring pulses out from it; the wordmark fades in below. The startup shows no loader.
 * The caller's real-work status shows at type step minus two while the app is not ready. When the sequence has run and
 * `ready` is true the whole screen fades out, `onLeaving` is called once as the exit starts (so the caller can mount what
 * comes next) and `onFinished` is called once when the fade ends. Without `ready` and `onFinished` the composition plays
 * and holds. A critical failure replaces the status and never exits. Still or reduced motion shows the final brand at
 * once and a ready app finishes with no fade.
 */
export function AppStartup({ status, failure, onRetry, retryLabel = "Retry", logo = "/astr-mark.png", still = false, ready = false, onLeaving, onFinished }: {
  status?: string; failure?: string; onRetry?: () => void; retryLabel?: string; logo?: string; still?: boolean;
  ready?: boolean; onLeaving?: () => void; onFinished?: () => void;
}) {
  const reduced = useReducedMotion();
  const calm = still || reduced;
  const [ran, setRan] = useState(false);
  useEffect(() => {
    if (calm) return;
    const timer = setTimeout(() => setRan(true), STARTUP_SEQUENCE_MS);
    return () => clearTimeout(timer);
  }, [calm]);
  // The exit needs the finished sequence and a ready app, and a failure never exits.
  const exiting = ready && !failure && (calm || ran);
  const leaving = exiting && !calm;
  const leavingCallback = useRef(onLeaving);
  const finished = useRef(onFinished);
  useEffect(() => { leavingCallback.current = onLeaving; finished.current = onFinished; });
  const announced = useRef(false);
  useEffect(() => {
    if (!exiting || announced.current) return;
    announced.current = true;
    leavingCallback.current?.();
  }, [exiting]);
  useEffect(() => {
    if (!exiting) return;
    const timer = setTimeout(() => finished.current?.(), calm ? 0 : STARTUP_EXIT_MS);
    return () => clearTimeout(timer);
  }, [exiting, calm]);
  return (
    <div className={`app-ui app-startup${still ? " is-still" : ""}${ready && !failure ? " is-ready" : ""}${leaving ? " is-leaving" : ""}`}>
      <div className="app-startup-sky gradient-moffat" aria-hidden="true" />
      <div className="app-startup-body">
        <div className="app-startup-brand">
          <div className="app-startup-mark">
            <span className="app-startup-ring" aria-hidden="true" />
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img className="app-startup-logo" src={logo} alt="" />
          </div>
          <p className="app-startup-name" role="heading" aria-level={2}>Astr</p>
        </div>
        <div className="app-startup-status" aria-live="polite">
          {failure ? <AppStatus kind="error" title={failure} actionLabel={onRetry ? retryLabel : undefined} onAction={onRetry} />
            : status && <div className="app-startup-wait"><div className="app-startup-wait-in"><p className="app-body">{status}</p></div></div>}
        </div>
      </div>
    </div>
  );
}
