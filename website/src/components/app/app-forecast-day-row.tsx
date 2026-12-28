"use client";

import { AppListRow, AppPill, AppSpinner } from "./app-foundations";
import "./app-ui.css";

/**
 * One night of the Forecast list. The caller supplies every word, from the same model and the same words as Home's sky hero: the row
 * draws no state, cause, cloud value or pill it was not given, and it computes nothing. The arrangement is the owner's decision OPEN-2:
 * the `title` (the weekday, or Today), then a subtitle whose first line is the `date` and the sky `state` joined by a middle dot and
 * whose second line is the `cause`; at the end a column capped at f144 holding the `cloud` value (text such as "Cloud 32%", or --:--
 * when there is none) and, only when a `note` is given, the one quiet info pill that says why. The Moon's percentage is not on the row.
 *
 * A night with weather coverage gives `onClick` and is a pressable list row. A night without coverage gives none: a static row at full
 * strength, never a button, which can never select a night. A `loading` row shows the title, the date and the spinner and is static
 * too. Every line of the title and subtitle shows, so at large text the row grows and nothing clips; the pill wraps inside the column.
 */
export function AppForecastDayRow({ title, date, state, cause, cloud, note, loading = false, selected = false, onClick }: {
  title: string; date: string; state?: string; cause?: string; cloud?: string; note?: string; loading?: boolean; selected?: boolean; onClick?: () => void;
}) {
  const subtitle = loading ? date : [state === undefined ? date : `${date} · ${state}`, cause].filter((line) => line !== undefined).join("\n");
  const end = loading
    ? <AppSpinner />
    : <span className="app-forecast-end">
      <span className="app-label-md">{cloud ?? <><span aria-hidden="true">--:--</span><span className="app-sr-only">Unavailable</span></>}</span>
      {note !== undefined && <AppPill text={note} quiet info />}
    </span>;
  return <div className="app-forecast-row">
    <AppListRow title={title} titleMaxLines={null} subtitle={subtitle} subtitleMaxLines={null} trailing={end} selected={selected} onClick={loading ? undefined : onClick} />
  </div>;
}
