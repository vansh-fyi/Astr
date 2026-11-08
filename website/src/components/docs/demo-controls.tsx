"use client";

import type { ReactNode } from "react";
import { AppIconTile } from "@/components/app/app-icons";

/**
 * The control row of a live demo. The left holds what the reader chooses: option buttons, or just a label when there
 * is nothing to choose. The right holds the playback controls as icon tiles, never text buttons.
 */
export function DemoControls({ label, options, children }: { label?: string; options?: ReactNode; children: ReactNode }) {
  return (
    <div className="docs-demo-controls">
      {options ? (
        <div className="docs-chip-row" role="group" aria-label={label}>
          {options}
        </div>
      ) : (
        <span className="docs-demo-controls-label">{label}</span>
      )}
      <div className="docs-demo-controls-actions">{children}</div>
    </div>
  );
}

/** Play when stopped, Pause when running. Its name says what pressing it does. */
export function PlayPauseTile({ playing, onToggle }: { playing: boolean; onToggle: () => void }) {
  return <AppIconTile glyph={playing ? "pause" : "play"} size="sm" label={playing ? "Pause" : "Play"} onClick={onToggle} />;
}

/** Starts the demo again from its first frame. */
export function ReplayTile({ onReplay }: { onReplay: () => void }) {
  return <AppIconTile glyph="replay" size="sm" label="Replay" onClick={onReplay} />;
}

/** For a demo that plays once and has no running state: a single Play tile. */
export function PlayTile({ onPlay, label = "Play" }: { onPlay: () => void; label?: string }) {
  return <AppIconTile glyph="play" size="sm" label={label} onClick={onPlay} />;
}
