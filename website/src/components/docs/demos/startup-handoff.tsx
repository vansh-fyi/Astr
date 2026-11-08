"use client";

import { useCallback, useState, useSyncExternalStore } from "react";
import { AppSpinner } from "@/components/app/app-foundations";
import { AppCloudBar, AppSkyHero, AppStartup, AppVisibilityCard } from "@/components/app/app-widgets";
import { DemoFrame } from "../documentation";
import { DemoControls, ReplayTile } from "../demo-controls";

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

function Handoff({ reduced, onReplay }: { reduced: boolean; onReplay: () => void }) {
  const [leaving, setLeaving] = useState(false);
  const [finished, setFinished] = useState(false);
  const startLeaving = useCallback(() => setLeaving(true), []);
  const finish = useCallback(() => setFinished(true), []);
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
          <div className="app-ui app-handoff">
            <div className="app-handoff-home app-screen">
              <div className="app-screen-body">
                <AppSkyHero title="Starry skies" cause="Limited by light pollution" />
                <AppCloudBar value={12} />
                <AppVisibilityCard zone={3} mpsas={21.2} />
              </div>
            </div>
            {leaving && (
              <div className="app-handoff-loading">
                <AppSpinner shape="logo" />
              </div>
            )}
            {!finished && <AppStartup still={reduced} ready={!reduced} onLeaving={startLeaving} onFinished={finish} />}
          </div>
        </div>
      </div>
    </DemoFrame>
  );
}

/**
 * The startup hand-off, composed from the components: Home underneath, `AppStartup` on top, and when its exit starts
 * (`onLeaving`) the Dialog's scrim with the logo `AppSpinner` fades in over the dimmed Home as the startup fades out.
 * Replay re-keys the subtree. With reduced motion the finished brand is shown and held, as the startup does.
 */
export function StartupHandoff() {
  const reduced = useReducedMotion();
  const [run, setRun] = useState(0);
  return <Handoff key={run} reduced={reduced} onReplay={() => setRun((count) => count + 1)} />;
}
