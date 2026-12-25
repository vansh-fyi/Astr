"use client";

import { useId, useLayoutEffect, useRef, type ReactNode } from "react";
import { AppPill, AppSectionHeader } from "./app-foundations";
import { AppBusyAction } from "./app-feedback";
import "./app-ui.css";

/** What a result group's provider reported. Mirrors `AstrSearchGroupStatus`. */
export type SearchGroupStatus = "none" | "searching" | "timedOut" | "offline" | "rateLimited" | "unsupported" | "unavailable" | "partial" | "truncated" | "confirmedMiss" | "paused";

/**
 * What each status is. `settled` states are announced once when they appear (every state but none and searching), `retry` states
 * may offer Retry (a timeout, an outage and a partial answer), and only the two statuses that name no service have `words`
 * of their own; the screen gives the rest, such as "JPL took too long". Only confirmedMiss says "No match".
 */
type SearchRule = { settled: boolean; retry: boolean; words?: string; spoken?: string };
const SEARCH_STATUS: Record<SearchGroupStatus, SearchRule> = {
  none: { settled: false, retry: false },
  searching: { settled: false, retry: false },
  timedOut: { settled: true, retry: true },
  offline: { settled: true, retry: false, words: "Offline", spoken: "Offline. Online results are not available" },
  rateLimited: { settled: true, retry: false },
  unsupported: { settled: true, retry: false },
  unavailable: { settled: true, retry: true },
  partial: { settled: true, retry: true },
  truncated: { settled: true, retry: false, words: "Showing the first 50 \u00b7 Refine your search", spoken: "Results were limited to 50. Refine your search" },
  confirmedMiss: { settled: true, retry: false },
  paused: { settled: true, retry: false },
};

/**
 * One result group: a labelled region holding the `label` as a section header, at most one quiet info pill and the `rows`, f8
 * apart in one column. The pill sits directly under the heading, so a group with a status and no rows is the heading and the
 * pill, never an empty card; a group with neither draws nothing.
 *
 * A status that can recover shows the small replay Retry beside the pill, never inside it, when `onRetry` is given. Pressing it
 * is the screen's cue to set `retryBusy`: the group then shows `busyText` as its own searching state, the Retry is gone and cannot
 * be pressed twice, and the answer replaces the status quietly. Focus that was on the Retry moves to the status line.
 *
 * A settled status is heard once through a live region that holds its spoken words (`spokenStatus`, else the words); the drawn
 * pill is hidden from assistive technology so the words are never read twice. Searching is read in place and never announced,
 * and the rows are not live, so local edits to them are never narrated.
 */
export function AppSearchGroup({ label, rows, status = "none", statusText, spokenStatus, onRetry, retryLabel = "Retry", retryBusy = false, busyText = "Searching" }: {
  label: string; rows: ReactNode[]; status?: SearchGroupStatus; statusText?: string; spokenStatus?: string; onRetry?: () => void; retryLabel?: string; retryBusy?: boolean; busyText?: string;
}) {
  const noteId = useId();
  const statusLine = useRef<HTMLDivElement>(null);
  const hadRetryFocus = useRef(false);
  const rule = SEARCH_STATUS[status];
  const busy = retryBusy && rule.retry;
  const shown: SearchGroupStatus = busy ? "searching" : status;
  useLayoutEffect(() => {
    if (!busy || !hadRetryFocus.current) return;
    hadRetryFocus.current = false;
    statusLine.current?.focus({ preventScroll: true });
  }, [busy]);
  if (rows.length === 0 && shown === "none") return null;
  const words = busy ? busyText : statusText ?? rule.words ?? busyText;
  const spoken = busy ? words : spokenStatus ?? rule.spoken ?? words;
  const retry = !busy && rule.retry && onRetry !== undefined;
  const press = () => { hadRetryFocus.current = true; onRetry?.(); };
  const settled = SEARCH_STATUS[shown].settled;
  return <section className="app-ui app-search-group" aria-label={label}>
    <AppSectionHeader label={label} />
    {shown !== "none" && <div ref={statusLine} className="app-search-status" tabIndex={-1}>
      <span className="app-search-pill" aria-hidden="true"><AppPill text={words} quiet info /></span>
      <span id={noteId} role="status" className="app-sr-only">{settled ? spoken : ""}</span>
      {!settled && <span className="app-sr-only">{spoken}</span>}
      {retry && <AppBusyAction label={retryLabel} icon="replay" describedBy={noteId} onClick={press} />}
    </div>}
    {rows.length > 0 && <div className="app-search-rows" role="list">{rows.map((row, index) => <div key={index} role="listitem">{row}</div>)}</div>}
  </section>;
}

/**
 * The one line under the search field: `text` names what was searched, at the label step in the muted role, wrapping. It is a
 * scope, never a claim of completeness and never a result count. When the whole search is partial, offline or truncated, the
 * optional `note` is the one quiet info pill under the line, in the same plain words as the group's. An empty `text` (the empty
 * query) draws nothing. It is not a live region: the groups announce their settled results.
 */
export function AppScopeLine({ text, note, spokenNote }: { text: string; note?: string; spokenNote?: string }) {
  if (text.trim() === "") return null;
  return <div className="app-ui app-scope-line">
    <p className="app-label-md">{text}</p>
    {note !== undefined && <AppPill text={note} spoken={spokenNote} quiet info />}
  </div>;
}
