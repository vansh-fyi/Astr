"use client";

import { useEffect, useState, type ReactNode } from "react";
import { AppGuidanceCard, type GuidanceMark, type GuidanceState } from "./app-guidance-card";
import { TIME } from "./tokens";

/**
 * Fixtures for the Guidance card page. Every verdict, magnitude, limit, altitude and time here is made up to show the layout:
 * nothing is observed, no ephemeris, sky model or forecast is behind it and no object is being judged. The words are the
 * ones the object detail uses.
 */
export type GuidanceCase = { state: GuidanceState; mark?: GuidanceMark; verdict?: string; reason?: string; note?: string; spokenNote?: string; retry?: boolean; retryLabel?: string; busyText?: string };

export const GUIDANCE_CASES: Record<string, GuidanceCase> = {
  loading: { state: "loading" },
  "visible-now": { state: "rated", verdict: "Visible now", reason: "Magnitude 3.4 against tonight\u2019s limit of about 4.5 here. At 62\u00b0 in the south." },
  "best-later": { state: "rated", mark: "clock", verdict: "Best at 23:40", reason: "Magnitude 3.4 against tonight\u2019s limit of about 4.5 here. Peaks at 62\u00b0 in the south." },
  "no-clouds": {
    state: "rated", verdict: "Visible now", reason: "Magnitude 3.4 against tonight\u2019s limit of about 4.5 here. At 62\u00b0 in the south.",
    note: "Cloud forecast unavailable \u00b7 Clouds not included", spokenNote: "Cloud forecast unavailable. The verdict does not include clouds", retry: true, retryLabel: "Retry cloud forecast", busyText: "Loading cloud forecast",
  },
  "no-window": { state: "noWindow", verdict: "Not observable tonight", reason: "Magnitude 7.1 is fainter than tonight\u2019s limit of about 4.5 here." },
  "too-cloudy": { state: "cloudOnly", verdict: "Too cloudy", reason: "Magnitude 3.4 is within tonight\u2019s limit of about 4.5 here, but forecast clouds cover all of the clear window." },
  unavailable: { state: "unavailable", note: "Guidance calculation unavailable", retry: true, retryLabel: "Retry guidance" },
  orbit: { state: "unavailable", note: "Orbit accuracy not yet verified" },
  "unknown-brightness": { state: "unknownBrightness", reason: "Peaks at 62\u00b0 in the south at 23:40.", spokenNote: "Brightness unknown. No naked-eye verdict" },
};

/** The narrow column and the large text of the previews, as the other pages' examples draw them. */
function Sized({ large, narrow, children }: { large: boolean; narrow: boolean; children: ReactNode }) {
  const text = large ? <div className="app-large-text">{children}</div> : children;
  return narrow ? <div className="mx-auto w-full max-w-f233">{text}</div> : text;
}

/** One card from the fixtures. Pressing a Retry shows the loading pill for a moment, then the fixture still cannot answer. */
export function AppGuidanceCardExample({ name = "visible-now", large = false, narrow = false }: { name?: string; large?: boolean; narrow?: boolean }) {
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    if (!busy) return;
    const reply = window.setTimeout(() => setBusy(false), TIME.f144);
    return () => window.clearTimeout(reply);
  }, [busy]);
  const c = GUIDANCE_CASES[name] ?? GUIDANCE_CASES["visible-now"];
  return <div className="w-full">
    <Sized large={large} narrow={narrow}>
      <AppGuidanceCard state={c.state} mark={c.mark} verdict={c.verdict} reason={c.reason} note={c.note} spokenNote={c.spokenNote}
        onRetry={c.retry ? () => setBusy(true) : undefined} retryLabel={c.retryLabel} retryBusy={busy} busyText={c.busyText} />
    </Sized>
  </div>;
}
