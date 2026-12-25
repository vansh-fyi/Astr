"use client";

import { useId } from "react";
import { AppPill, AppSpinner } from "./app-foundations";
import { AppBusyAction } from "./app-feedback";
import { Glyph, type GlyphName } from "./app-icons";
import "./app-ui.css";

/**
 * What the naked-eye guidance card is saying. Mirrors `AstrGuidanceState`, in the same order.
 * - `loading`: the answer has not arrived; the verdict cell is `--:--` with the spinner.
 * - `rated`: a verdict with its evidence ("Visible now", "Best at 23:40").
 * - `noWindow`: no clear-sky window tonight ("Not observable tonight"), a result of geometry and sky brightness.
 * - `cloudOnly`: a usable clear-sky window that the forecast clouds rule out ("Too cloudy"). Never the same as `noWindow`.
 * - `unavailable`: no verdict can be given (no position, no sky limit, a failed calculation); `--:--` and the one pill.
 * - `unknownBrightness`: brightness is not known, so no naked-eye verdict: `--:--`, position and timing only.
 */
export type GuidanceState = "loading" | "rated" | "noWindow" | "cloudOnly" | "unavailable" | "unknownBrightness";

/** The mark before a rated verdict: the eye for "Visible now" and "Visible at 22:00", the clock for "Best at 23:40". */
export type GuidanceMark = "eye" | "clock";

/**
 * What each state is. `verdict` states need the verdict words from the screen, `glyph` is the state's own mark (rated takes
 * the eye or the clock from `mark`), `retry` states may offer the one small Retry beside the pill, and only the two states that
 * name no cause have `note` words of their own; for the rest the screen gives the pill its words.
 */
type GuidanceRule = { verdict: boolean; glyph: GlyphName | null; retry: boolean; note?: string };
const GUIDANCE_STATE: Record<GuidanceState, GuidanceRule> = {
  loading: { verdict: false, glyph: null, retry: false, note: "Loading guidance" },
  rated: { verdict: true, glyph: "eye", retry: true },
  noWindow: { verdict: true, glyph: "eye-off", retry: false },
  cloudOnly: { verdict: true, glyph: "cloud", retry: false },
  unavailable: { verdict: false, glyph: null, retry: true },
  unknownBrightness: { verdict: false, glyph: null, retry: false, note: "Brightness unknown \u00b7 No naked-eye verdict" },
};

/** What a verdict cell with no verdict says aloud: it draws `--:--`, which is never read as characters. */
const NO_VERDICT = "No verdict";

/**
 * The naked-eye verdict on plain glass (no glow): the mark with the verdict word at the title step, one reason line at the body
 * step that leads with the evidence, and at most one quiet info pill under them when anything is unknown. A state with no
 * verdict draws `--:--` in the verdict cell in place of the words, never a guess.
 *
 * The pill is the card's only explanation: when `note` is omitted the loading and unknown-brightness states use their own words,
 * and a rated, no-window or cloud-only card with nothing unknown draws no pill. A recoverable pill (rated with a missing cloud
 * forecast, or an unavailable calculation) may show the small replay Retry beside it, never inside it, when `onRetry` is given.
 * Pressing it is the screen's cue to set `retryBusy`: the card keeps its verdict and reason, the pill reads `busyText`, and the
 * Retry is gone so it cannot be pressed twice. The card is one labelled group for assistive technology and is not a live region.
 */
export function AppGuidanceCard({ state, verdict, reason, note, spokenNote, mark = "eye", onRetry, retryLabel = "Retry", retryBusy = false, busyText = "Loading guidance" }: {
  state: GuidanceState; verdict?: string; reason?: string; note?: string; spokenNote?: string; mark?: GuidanceMark; onRetry?: () => void; retryLabel?: string; retryBusy?: boolean; busyText?: string;
}) {
  const noteId = useId();
  const rule = GUIDANCE_STATE[state];
  const busy = retryBusy && rule.retry;
  const words = busy ? busyText : note ?? rule.note;
  const glyph: GlyphName | null = state === "rated" && mark === "clock" ? "clock" : rule.glyph;
  const spinning = state === "loading" || (busy && !rule.verdict);
  const retry = !busy && rule.retry && onRetry !== undefined && words !== undefined;
  return <div className="app-ui app-card app-guidance" role="group" aria-label="Observing guidance">
    <div className="app-guidance-verdict">
      {rule.verdict
        ? <>{glyph !== null && <span className="app-guidance-mark" aria-hidden="true"><Glyph name={glyph} /></span>}<p className="app-title">{verdict}</p></>
        : <>{spinning && <AppSpinner />}<p className="app-title"><span aria-hidden="true">--:--</span>{!spinning && <span className="app-sr-only">{NO_VERDICT}</span>}</p></>}
    </div>
    {reason !== undefined && reason !== "" && <p className="app-body">{reason}</p>}
    {words !== undefined && <div className="app-guidance-note">
      <AppPill id={noteId} text={words} spoken={busy ? undefined : spokenNote} quiet info />
      {retry && <AppBusyAction label={retryLabel} icon="replay" describedBy={noteId} onClick={onRetry} />}
    </div>}
  </div>;
}
