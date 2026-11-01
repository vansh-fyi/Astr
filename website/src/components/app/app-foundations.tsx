"use client";

import "./app-ui.css";

export function AppSpinner({ still = false }: { still?: boolean } = {}) {
  return <span className={`app-spinner${still ? " is-still" : ""}`} role="status" aria-label="Loading" />;
}
