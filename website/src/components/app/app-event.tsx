"use client";

import { useId, type ReactNode } from "react";
import { AppListRow, AppHitTarget, AppPill, AppSectionHeader, AppSpinner, type RowVisibility } from "./app-foundations";
import { AppBusyAction } from "./app-feedback";
import { AppIconTile, type GlyphName } from "./app-icons";
import "./app-ui.css";

/**
 * What an event row says on its one line. An informational event (an equinox) gives `time` only; a rateable event gives
 * `visibility` only (the tag, the local window and an optional note). Never both: the row says each thing once.
 */
type EventLine = { time?: string; visibility?: undefined } | { time?: undefined; visibility: RowVisibility };

/**
 * One event of the sky as a static card row: a decorative round mark for the event type, the name wrapping in full, then
 * exactly one line. The row is never a button (no hover, no press); the map button is its only control.
 *
 * The leading mark is the small icon tile (34), decorative and round, so it is hidden from assistive technology and has
 * no states; the type is told apart by the shape of `glyph` and by the name, never by hue. A rateable event's `visibility`
 * is the list row's visibility slot, with its tone supplied by the caller from the one Objects mapping. `hasMap` adds the one
 * trailing small map tile in a 55 hit area, named `mapLabel` then the event name; an event with no associated object draws
 * no button and no placeholder: a rateable event's tag then takes that place at the end, and its window and note are the row's one line. The caller words and times everything, in 24-hour form, and the row computes nothing.
 */
export function AppEventRow({ name, glyph, time, visibility, hasMap = false, onMap, mapLabel = "Show on Sky Map" }: {
  name: string; glyph: GlyphName; hasMap?: boolean; onMap?: () => void; mapLabel?: string;
} & EventLine) {
  const tag = hasMap ? undefined : visibility;
  const line = tag ? [tag.window, tag.note].filter(Boolean).join(" · ") || undefined : time;
  const heard = tag && (tag.spoken ?? [tag.label, tag.window, tag.note].filter(Boolean).join(", "));
  return <div className="app-event-row">
    <AppListRow
      title={name} titleMaxLines={null} text="medium" subtitle={line} spokenSubtitle={line && heard} subtitleMaxLines={null} visibility={tag ? undefined : visibility}
      leading={<AppIconTile glyph={glyph} size="sm" label={name} decorative />}
      trailing={hasMap ? <AppHitTarget><AppIconTile glyph="map" size="sm" label={`${mapLabel}, ${name}`} onClick={onMap} /></AppHitTarget> : tag && <><span aria-hidden="true"><AppPill text={tag.label} quiet={tag.quiet} info={tag.quiet} tone={tag.tone} /></span>{!line && <span className="app-sr-only">{heard}</span>}</>}
    />
  </div>;
}

/**
 * What the events section shows. The six states are distinct and never share words, so an outage is never presented as a quiet night:
 * `loading` is the header with a spinner and no rows; `events` draws the date groups; `empty` is a valid empty period, the header and
 * one caption line; `failure` is the source failing, one quiet info pill with a Retry only when it can recover; `unsupported` is the
 * date not being supported; `noNight` is a night with no darkness, one quiet info pill under the header and then the informational
 * events as normal.
 */
export type EventListState = "loading" | "events" | "empty" | "failure" | "unsupported" | "noNight";

/** The words of a source failure (the same as the Home hero's load failure) and of an unsupported date. */
export const EVENT_FAILURE_WORDS = "Couldn’t load this information. Try again.";
export const EVENT_UNSUPPORTED_WORDS = "Date not supported";

/**
 * One date group: the `rows` (AppEventRow elements) of one observing date. With a `label`, the full date, it is a plain glass card of
 * its own: the date as its subheader, then the rows, in a labelled region named by the date and heard once. With none it is Home's flat
 * Events of today: no card, no date, no region. `note` is the group's one quiet info pill, before the rows; `unsupported` replaces the
 * rows with the one pill "Date not supported".
 */
export type EventGroup = { label?: string; rows?: ReactNode[]; note?: string; unsupported?: boolean };

/**
 * The events section, shared by Home's Events of today and Forecast's Upcoming events so both show the same states in the same words.
 * It is the large, centred section header named `title` (a spinner in its trailing slot while loading), then one state under it. The date
 * groups are f13 apart and their rows f8 apart; a dated group is its own card. The whole section, header included, sits in one plain glass
 * card. A night's missing weather is the row's own note (Clouds not included, per row): the list adds nothing for it. `onRetry` is given
 * only when a failure can recover.
 */
export function AppEventList({ title, state, groups = [], caption, onRetry, retryLabel = "Retry" }: {
  title: string; state: EventListState; groups?: EventGroup[]; caption?: string; onRetry?: () => void; retryLabel?: string;
}) {
  const failureId = useId();
  const pill = (words: string, id?: string) => <div role="status" className="app-event-pill"><AppPill text={words} id={id} quiet info /></div>;
  const drawsGroups = state === "events" || state === "noNight";
  return <div className="app-ui app-card app-event-list">
    <AppSectionHeader large label={title} trailing={state === "loading" ? <AppSpinner /> : undefined} />
    {state === "empty" && <p className="app-heading app-event-caption" role="status">{caption}</p>}
    {state === "failure" && <div className="app-event-status">
      {pill(EVENT_FAILURE_WORDS, failureId)}
      {onRetry && <AppBusyAction label={retryLabel} icon="replay" describedBy={failureId} onClick={onRetry} />}
    </div>}
    {state === "unsupported" && pill(EVENT_UNSUPPORTED_WORDS)}
    {state === "noNight" && pill(caption ?? "")}
    {drawsGroups && groups.length > 0 && <div className="app-event-groups">
      {groups.map((group, index) => {
        const rows = <div className="app-event-rows" role="list">
          {group.unsupported ? pill(EVENT_UNSUPPORTED_WORDS) : <>
            {group.note !== undefined && pill(group.note)}
            {(group.rows ?? []).map((row, at) => <div key={at} role="listitem">{row}</div>)}
          </>}
        </div>;
        return group.label === undefined
          ? <section key={index} className="app-event-group">{rows}</section>
          : <section key={index} className="app-card app-event-group" aria-label={group.label}>
            <p className="app-heading app-event-date" aria-hidden="true">{group.label}</p>
            {rows}
          </section>;
      })}
    </div>}
  </div>;
}
