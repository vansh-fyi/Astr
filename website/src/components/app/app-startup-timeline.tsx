"use client";

import { useEffect, useState, useSyncExternalStore } from "react";
import { AppStartup } from "./app-widgets";
import { TIME } from "./tokens";

const QUERY = "(prefers-reduced-motion: reduce)";

function subscribe(onChange: () => void): () => void {
  const query = window.matchMedia(QUERY);
  query.addEventListener("change", onChange);
  return () => query.removeEventListener("change", onChange);
}

/** True when the reader asked for reduced motion; the server snapshot is true, so nothing moves before the page is live. */
function useReducedMotion(): boolean {
  return useSyncExternalStore(subscribe, () => window.matchMedia(QUERY).matches, () => true);
}

/** The introduction ends when the ring has finished: logo fade and dip (f55 + f21), then the release and ring (f89). */
const INTRO = TIME.f55 + TIME.f21 + TIME.f89;

function Timeline({ reduced, onReplay }: { reduced: boolean; onReplay: () => void }) {
  const [leaving, setLeaving] = useState(false);
  useEffect(() => {
    if (reduced) return;
    const timer = setTimeout(() => setLeaving(true), INTRO);
    return () => clearTimeout(timer);
  }, [reduced]);
  return (
    <div className="app-startup-demo">
      <div className="app-startup-frame">
        <div className={`app-startup-timeline${leaving && !reduced ? " is-leaving" : ""}`}>
          <div className="app-startup-timeline-home app-screen">
            <p className="app-label-md">Home appears here</p>
          </div>
          <AppStartup status="Finding your location" still={reduced} />
        </div>
      </div>
      <button type="button" className="app-ui app-button is-outline is-sm" onClick={onReplay}>
        Replay
      </button>
    </div>
  );
}

/**
 * The startup animation on the time ladder, a PROPOSAL for owner review. It reuses AppStartup and changes only
 * the timing, through the .app-startup-timeline rules in app-ui.css. The timeline runs in the stylesheet; this
 * component adds the leaving class when the introduction has ended and replays by re-keying the subtree.
 */
export function AppStartupTimeline() {
  const reduced = useReducedMotion();
  const [run, setRun] = useState(0);
  return <Timeline key={run} reduced={reduced} onReplay={() => setRun((r) => r + 1)} />;
}
