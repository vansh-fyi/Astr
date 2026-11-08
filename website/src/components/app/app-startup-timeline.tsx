"use client";

import { useEffect, useState, useSyncExternalStore } from "react";
import { AppCloudBar, AppSkyHero, AppStartup, AppVisibilityCard } from "./app-widgets";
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
 * The introduction ends when the finished brand has held for f55 after the ring: logo fade and dip (f55 + f21), the release
 * and ring (f89), then the hold (f55). The startup shows no loader; the loader waits behind it on the dimmed Home screen.
 */
const INTRO = TIME.f55 + TIME.f21 + TIME.f89 + TIME.f55;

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
            <div className="app-startup-timeline-home app-screen">
              <div className="app-screen-body">
                <AppSkyHero title="Starry skies" cause="Limited by light pollution" />
                <AppCloudBar value={12} />
                <AppVisibilityCard zone={3} mpsas={21.2} />
              </div>
            </div>
            <div className="app-startup-timeline-loading">
              <span className="app-startup-timeline-loader" role="status" aria-label="Loading">
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src="/astr-mark.png" alt="" />
              </span>
            </div>
            <div className="app-startup-timeline-sky gradient-moffat" aria-hidden="true" />
            <AppStartup logo="/astr-mark.png" still={reduced} />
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
