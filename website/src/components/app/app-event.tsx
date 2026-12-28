"use client";

import { AppListRow, AppHitTarget, type RowVisibility } from "./app-foundations";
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
 * The leading mark is the icon tile at its default 55, decorative and round, so it is hidden from assistive technology and has
 * no states; the type is told apart by the shape of `glyph` and by the name, never by hue. A rateable event's `visibility`
 * is the list row's visibility slot, with its tone supplied by the caller from the one Objects mapping. `hasMap` adds the one
 * trailing small map tile in a 55 hit area, named `mapLabel` then the event name; an event with no associated object draws
 * no button and no placeholder. The caller words and times everything, in 24-hour form, and the row computes nothing.
 */
export function AppEventRow({ name, glyph, time, visibility, hasMap = false, onMap, mapLabel = "Show on Sky Map" }: {
  name: string; glyph: GlyphName; hasMap?: boolean; onMap?: () => void; mapLabel?: string;
} & EventLine) {
  return <div className="app-event-row">
    <AppListRow
      title={name} titleMaxLines={null} subtitle={time} subtitleMaxLines={null} visibility={visibility}
      leading={<AppIconTile glyph={glyph} label={name} decorative />}
      trailing={hasMap ? <AppHitTarget><AppIconTile glyph="map" size="sm" label={`${mapLabel}, ${name}`} onClick={onMap} /></AppHitTarget> : undefined}
    />
  </div>;
}
