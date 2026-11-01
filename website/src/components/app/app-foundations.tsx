"use client";

import "./app-ui.css";
import type { ReactNode } from "react";
import { Glyph } from "./app-icons";

export type SpinnerShape = "ring" | "star";

/** The loading mark in the accent, named Loading. The ring is the ordinary mark; the star is for startup only. */
export function AppSpinner({ still = false, shape = "ring" }: { still?: boolean; shape?: SpinnerShape } = {}) {
  return <span className={`app-spinner${shape === "star" ? " is-star" : ""}${still ? " is-still" : ""}`} role="status" aria-label="Loading">
    {shape === "star" && <Glyph name="star" />}
  </span>;
}

export function AppHitTarget({ children }: { children: ReactNode }) {
  return <span className="app-hit-target" onClick={(event) => {
    if (event.target === event.currentTarget) event.currentTarget.querySelector<HTMLButtonElement>("button")?.click();
  }}>{children}</span>;
}
