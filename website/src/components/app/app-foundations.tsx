"use client";

import "./app-ui.css";
import type { ReactNode } from "react";
import { Glyph } from "./app-icons";

export type SpinnerShape = "ring" | "star" | "logo";

/**
 * The loading mark in the accent, named Loading. The ring is the ordinary mark; the logo draws the mark image (`logo`, the
 * Astr mark by default) with no container, rising and settling then turning once about the vertical axis. The star is still
 * used by the startup until the startup is rebuilt on the logo.
 */
export function AppSpinner({ still = false, shape = "ring", logo = "/astr-mark.png" }: { still?: boolean; shape?: SpinnerShape; logo?: string } = {}) {
  return <span className={`app-spinner${shape === "star" ? " is-star" : shape === "logo" ? " is-logo" : ""}${still ? " is-still" : ""}`} role="status" aria-label="Loading">
    {shape === "star" && <Glyph name="star" />}
    {/* eslint-disable-next-line @next/next/no-img-element */}
    {shape === "logo" && <img src={logo} alt="" />}
  </span>;
}

export function AppHitTarget({ children }: { children: ReactNode }) {
  return <span className="app-hit-target" onClick={(event) => {
    if (event.target === event.currentTarget) event.currentTarget.querySelector<HTMLButtonElement>("button")?.click();
  }}>{children}</span>;
}
