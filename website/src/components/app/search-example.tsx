"use client";

import { useEffect, useState, type ReactNode } from "react";
import { AppListRow } from "./app-foundations";
import { Glyph } from "./app-icons";
import { AppScopeLine, AppSearchGroup, type SearchGroupStatus } from "./app-search";
import { TIME } from "./tokens";

/**
 * Fixtures for the Search group and Scope line pages. Every row and every status here is made up to show the layout: nothing
 * is searched, no provider is called and no result is a catalogue answer. The words are the ones the Objects search uses.
 */
export type SearchCase = { family: string; status: SearchGroupStatus; text?: string; spoken?: string; retry?: boolean; retryLabel?: string; busyText?: string; withRows?: string };

export const SEARCH_CASES: Record<string, SearchCase> = {
  none: { family: "Small bodies", status: "none" },
  searching: { family: "Small bodies", status: "searching", text: "Searching JPL", spoken: "Searching JPL for small bodies" },
  "timed-out": { family: "Small bodies", status: "timedOut", text: "JPL took too long", spoken: "JPL took too long to answer. Retry", retry: true, retryLabel: "Retry JPL", busyText: "Searching JPL" },
  unreachable: { family: "Small bodies", status: "unavailable", text: "Couldn\u2019t reach JPL", spoken: "Couldn\u2019t reach JPL. This is not a missing result. Retry", retry: true, retryLabel: "Retry JPL", busyText: "Searching JPL" },
  offline: { family: "Small bodies", status: "offline", withRows: "Offline \u00b7 Showing saved results" },
  "rate-limited": { family: "Small bodies", status: "rateLimited", text: "JPL is busy \u00b7 Try again shortly", spoken: "JPL is limiting requests. Try again shortly" },
  paused: { family: "Satellites", status: "paused", text: "Satellite search paused", spoken: "Satellite search is paused. No retry time is promised" },
  unsupported: { family: "Small bodies", status: "unsupported", text: "JPL can\u2019t search this way \u00b7 Try a designation", spoken: "This provider cannot answer a search like this. Try a designation" },
  "not-available": { family: "Satellites", status: "unavailable", text: "Satellite search not available", spoken: "Satellite search is not available in this version" },
  partial: { family: "Small bodies", status: "partial", text: "Partial results \u00b7 JPL did not answer", spoken: "Some sources did not answer", retry: true, retryLabel: "Retry JPL", busyText: "Searching JPL" },
  truncated: { family: "Small bodies", status: "truncated" },
  "confirmed-miss": { family: "Small bodies", status: "confirmedMiss", text: "No match in Popular objects and live JPL", spoken: "No match in Popular objects and live JPL" },
};

/** Made-up rows in the one result row form: the title, the designation and family, and the chevron. */
const ROWS: Record<string, { title: string; subtitle: string }[]> = {
  "Small bodies": [{ title: "Ceres", subtitle: "1 Ceres \u00b7 Dwarf planet" }, { title: "Vesta", subtitle: "4 Vesta \u00b7 Asteroid" }],
  Satellites: [{ title: "Example satellite", subtitle: "NORAD 99999 \u00b7 Satellite" }],
};
const LONG_ROW = { title: "Comet C/2025 R3-B (PANSTARRS) fragment", subtitle: "C/2025 R3-B \u00b7 Comet fragment \u00b7 Also known as PANSTARRS B, C/2025 R3 B" };
const LONG_STATUS = "Partial results \u00b7 JPL and the name index did not answer in time";

const rowElements = (family: string, long: boolean): ReactNode[] => {
  const base = ROWS[family] ?? [];
  const rows = long ? [LONG_ROW, ...base.slice(1)] : base;
  return rows.map((row) => <AppListRow key={row.title} title={row.title} subtitle={row.subtitle} subtitleMaxLines={null} trailing={<Glyph name="chevron-right" />} onClick={() => undefined} />);
};

/** The narrow column and the large text of the previews, as the other pages' examples draw them. */
function Sized({ large, narrow, children }: { large: boolean; narrow: boolean; children: ReactNode }) {
  const text = large ? <div className="app-large-text">{children}</div> : children;
  return narrow ? <div className="mx-auto w-full max-w-f233">{text}</div> : text;
}

/** One group from the fixtures. Pressing its Retry shows the searching state for a moment, then the fixture's provider still does not answer. */
export function AppSearchGroupExample({ name = "none", rows = true, long = false, large = false, narrow = false }: { name?: string; rows?: boolean; long?: boolean; large?: boolean; narrow?: boolean }) {
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    if (!busy) return;
    const reply = window.setTimeout(() => setBusy(false), TIME.f144);
    return () => window.clearTimeout(reply);
  }, [busy]);
  const c = SEARCH_CASES[name] ?? SEARCH_CASES.none;
  const text = long && c.status === "partial" ? LONG_STATUS : rows && c.withRows ? c.withRows : c.text;
  return <div className="w-full">
    <Sized large={large} narrow={narrow}>
      <AppSearchGroup label={long ? "Small bodies and the comet fragments that share a designation" : c.family} rows={rows ? rowElements(c.family, long) : []} status={c.status} statusText={text}
        spokenStatus={rows && c.withRows ? "Offline. Online results are not available" : c.spoken} onRetry={c.retry ? () => setBusy(true) : undefined} retryLabel={c.retryLabel} retryBusy={busy} busyText={c.busyText} />
    </Sized>
  </div>;
}

export const SCOPE_WORDS: Record<string, string> = {
  searching: "Searching Popular objects",
  searched: "Searched Popular objects and live JPL",
  offline: "Popular objects only",
  satellites: "Searched Popular objects and active satellites",
  index: "Searched Popular objects and name index",
  long: "Searched Popular objects, active satellites, the name index and live JPL",
};
export const SCOPE_NOTES: Record<string, { text: string; spoken: string }> = {
  partial: { text: "Partial results \u00b7 Some sources did not answer", spoken: "Some sources did not answer" },
  offline: { text: "Offline \u00b7 Showing saved results", spoken: "Offline. Online results are not available" },
  truncated: { text: "Showing the first 50 \u00b7 Refine your search", spoken: "Results were limited to 50. Refine your search" },
};

export function AppScopeLineExample({ scope = "searched", note = "none", large = false, narrow = false }: { scope?: string; note?: string; large?: boolean; narrow?: boolean }) {
  const n = SCOPE_NOTES[note];
  return <div className="w-full"><Sized large={large} narrow={narrow}><AppScopeLine text={SCOPE_WORDS[scope] ?? SCOPE_WORDS.searched} note={n?.text} spokenNote={n?.spoken} /></Sized></div>;
}
