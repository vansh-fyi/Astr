"use client";

import { AppButton } from "./app-icons";
import { AppHitTarget, AppSpinner } from "./app-foundations";
import "./app-ui.css";

export type StatusKind = "loading" | "empty" | "offline" | "unavailable" | "error";

export function AppStatus({ kind, title, detail, actionLabel, onAction }: { kind: StatusKind; title: string; detail?: string; actionLabel?: string; onAction?: () => void }) {
  return <div className="app-ui app-status" role="status">
    {kind === "loading" && <AppSpinner />}
    {kind === "error" && <span className="app-error-mark" aria-label="Error">!</span>}
    <p className="app-heading">{title}</p>{detail && <p className="app-label-sm">{detail}</p>}
    {onAction && actionLabel && <AppHitTarget><AppButton variant="glass" size="sm" wrapLabel onClick={onAction}>{actionLabel}</AppButton></AppHitTarget>}
  </div>;
}

