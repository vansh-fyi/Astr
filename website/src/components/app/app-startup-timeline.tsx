"use client";

import { useEffect, useState, useSyncExternalStore } from "react";
import { AppStartup } from "./app-widgets";
import { DemoFrame } from "../docs/documentation";
import { DemoControls, ReplayTile } from "../docs/demo-controls";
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

/**
 * The introduction ends once the star and status have been on for f89: logo fade and dip (f55 + f21), the wordmark
 * step (f55), then the star's own hold, one ladder step above the fade that brought it in.
 */
const INTRO = TIME.f55 + TIME.f21 + TIME.f55 + TIME.f89;

function Timeline({ reduced, onReplay }: { reduced: boolean; onReplay: () => void }) {
  const [leaving, setLeaving] = useState(false);
  useEffect(() => {
    if (reduced) return;
    const timer = setTimeout(() => setLeaving(true), INTRO);
    return () => clearTimeout(timer);
  }, [reduced]);
  return (
    <DemoFrame
      controls={
        <DemoControls label="Startup sequence">
          <ReplayTile onReplay={onReplay} />
        </DemoControls>
      }
    >
      <div className="docs-phone">
        <div className="app-startup-frame">
          <div className={`app-startup-timeline${leaving && !reduced ? " is-leaving" : ""}`}>
            <div className="app-startup-timeline-home" />
            <div className="app-startup-timeline-sky gradient-moffat" aria-hidden="true" />
            <AppStartup status="Finding your location" logo="/astr-mark.png" still={reduced} />
          </div>
        </div>
      </div>
    </DemoFrame>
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
