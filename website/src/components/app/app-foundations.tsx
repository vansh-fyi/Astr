"use client";

import "./app-ui.css";
import type { ReactNode } from "react";

export function AppSpinner({ still = false }: { still?: boolean } = {}) {
  return <span className={`app-spinner${still ? " is-still" : ""}`} role="status" aria-label="Loading" />;
}

export function AppHitTarget({ children }: { children: ReactNode }) {
  return <span className="app-hit-target" onClick={(event) => {
    if (event.target === event.currentTarget) event.currentTarget.querySelector<HTMLButtonElement>("button")?.click();
  }}>{children}</span>;
}

