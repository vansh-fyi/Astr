"use client";

import { AppListRow, AppPill, AppRatingBars, AppSpinner } from "./app-foundations";
import "./app-ui.css";

/**
 * One night of the Forecast list. The caller supplies every word, from the same model and the same words as Home's sky hero: the row
 * draws no state, bars, cloud value or pill it was not given, and it computes nothing. The arrangement is the owner's decision
 * OPEN-2, amended on 2026-12-31: the `title` (the weekday, or Today) and the `date` in one line, such as "Today, 31 Dec", and under
 * it the `cloud` value (text such as "Cloud 32%", or --:-- when there is none), at step -1; at the end a column capped at f144 holding
 * the sky `state` over five bars, `bars` of them lit, and, only when a `note` is given, the one quiet info pill that says why a value is
 * missing. No `bars` draws none.
 *
 * A night with weather coverage gives `onClick` and is a pressable list row. A night without coverage gives none: a static row at full
 * strength, never a button, which can never select a night. A `loading` row shows the title, the date and the spinner and is static
 * too. Every line of the title and subtitle shows, so at large text the row grows and nothing clips; the pill wraps inside the column.
 */
export function AppForecastDayRow({ title, date, state, bars, cloud, note, loading = false, selected = false, onClick }: {
  title: string; date: string; state?: string; bars?: number; cloud?: string; note?: string; loading?: boolean; selected?: boolean; onClick?: () => void;
}) {
  const end = loading
    ? <AppSpinner />
    : <span className="app-forecast-end">
      {state !== undefined && <span className="app-heading">{state}</span>}
      {bars !== undefined && <AppRatingBars lit={bars} />}
      {note !== undefined && <AppPill text={note} quiet info />}
    </span>;
  return <div className="app-forecast-row">
    <AppListRow title={`${title}, ${date}`} titleMaxLines={null} text="medium" subtitle={loading ? undefined : cloud ?? "--:--"} spokenSubtitle={loading || cloud !== undefined ? undefined : "Unavailable"} subtitleMaxLines={null} trailing={end} selected={selected} onClick={loading ? undefined : onClick} />
  </div>;
}
