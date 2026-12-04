"use client";

import { useEffect, useId, useRef, type ReactNode, type MouseEvent } from "react";
import { AppButton, AppIconTile, type GlyphName } from "./app-icons";
import { AppHitTarget, AppSpinner } from "./app-foundations";
import "./app-ui.css";
import type { Tone } from "./tokens";

export type StatusKind = "loading" | "empty" | "offline" | "unavailable" | "error";

/** A compact glass action for a local retry or recovery, at least one scale
 * wider than the compact button (see .app-busy-action); it never promises a
 * result. `describedBy` points the button at the words it recovers, such as
 * the info pill it sits beside. With `icon` it is the small icon tile instead
 * (34, in space grey, named by `label`) inside the 55 hit target, as the text
 * field's clear button is: the Retry beside an info pill uses the `replay`
 * glyph. It has no busy look: once it is pressed, the component that owns it
 * shows its own Loading variant until the answer, so it is gone and cannot be
 * pressed twice (owner decision, 4 December 2026). */
export function AppBusyAction({ label, onClick, describedBy, icon }: { label: string; onClick: () => void; describedBy?: string; icon?: GlyphName }) {
  return <span className="app-busy-action">
    <AppHitTarget>
      {icon
        ? <AppIconTile glyph={icon} size="sm" tone="space-grey" label={label} describedBy={describedBy} onClick={onClick} />
        : <AppButton variant="glass" size="sm" wrapLabel describedBy={describedBy} onClick={onClick}>{label}</AppButton>}
    </AppHitTarget>
  </span>;
}

/** A named data state with an optional action. While the action runs (`actionBusy`) the status is the spinner alone,
 * with no title, detail or action, so nothing can be pressed twice; the spinner announces Loading. */
export function AppStatus({ kind, title, detail, actionLabel, onAction, actionBusy = false }: { kind: StatusKind; title: string; detail?: string; actionLabel?: string; onAction?: () => void; actionBusy?: boolean }) {
  if (actionBusy) return <div className="app-ui app-status" role="status"><AppSpinner /></div>;
  return <div className="app-ui app-status" role="status">
    {kind === "loading" && <AppSpinner />}
    {kind === "error" && <span className="app-error-mark" aria-label="Error">!</span>}
    <p className="app-heading">{title}</p>{detail && <p className="app-label-sm">{detail}</p>}
    {onAction && actionLabel && <AppBusyAction label={actionLabel} onClick={onAction} />}
  </div>;
}

export function AppToast({ message, kind = "info", duration, onDismiss }: { message: string; kind?: "info" | "error"; duration?: number; onDismiss: () => void }) {
  // A new message replaces the shown one and restarts its expiry; a parent re-render does not.
  const dismiss = useRef(onDismiss);
  useEffect(() => { dismiss.current = onDismiss; }, [onDismiss]);
  const empty = message.trim() === "";
  useEffect(() => {
    if (empty) return;
    const timer = window.setTimeout(() => dismiss.current(), duration ?? (kind === "error" ? 5000 : 3000));
    return () => window.clearTimeout(timer);
  }, [empty, message, kind, duration]);
  if (empty) return null;
  return <div className="app-ui app-toast" role="status" aria-live="polite" aria-atomic="true">
    {kind === "error" && <span className="app-error-mark" role="img" aria-label="Error">!</span>}
    <span className="app-label-md app-toast-message">{message}</span>
    <AppHitTarget><AppButton variant="glass" size="sm" onClick={() => dismiss.current()}>Dismiss</AppButton></AppHitTarget>
  </div>;
}

let activeModal: HTMLDialogElement | null = null;

function useModal(open: boolean, fallbackFocus?: HTMLElement | null) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const dialog = ref.current;
    if (!dialog) return;
    let previousFocus: Element | null = null;
    // Restore focus before a waiting modal opens, so the next one records the real trigger.
    const release = () => {
      if (activeModal !== dialog || dialog.open) return;
      const target = previousFocus instanceof HTMLElement && previousFocus.isConnected && !dialog.contains(previousFocus)
        ? previousFocus : fallbackFocus;
      previousFocus = null;
      target?.focus();
      activeModal = null;
      window.dispatchEvent(new Event("astr-modal-change"));
    };
    const sync = () => {
      if (open && !dialog.open && !activeModal) {
        previousFocus = document.activeElement;
        activeModal = dialog;
        dialog.showModal();
      } else if (!open && dialog.open) dialog.close();
    };
    dialog.addEventListener("close", release);
    window.addEventListener("astr-modal-change", sync);
    sync();
    return () => {
      window.removeEventListener("astr-modal-change", sync);
      dialog.removeEventListener("close", release);
      if (dialog.open) dialog.close();
      if (activeModal === dialog) release();
    };
  }, [open, fallbackFocus]);
  return ref;
}

function outside(event: MouseEvent<HTMLDialogElement>) {
  if (event.target !== event.currentTarget) return false;
  const rect = event.currentTarget.getBoundingClientRect();
  return event.clientX < rect.left || event.clientX > rect.right || event.clientY < rect.top || event.clientY > rect.bottom;
}

/** Bottom sheet. An expanding sheet opens at the tall share (major times one plus minor) unless snapped to minor or major;
 * an optional footer stays fixed under the scrolling body. The header puts the optional `trailing` controls and Close in one
 * row f3 apart, in space grey, drawn 34 with no 55 hit area (the owner's decision of 2026-11-22; see the Focus and hit
 * targets page). `trailing` takes raw small glass buttons, so the group can set their tone. */
export function AppSheet({ open, title, subtitle, expand = true, snap = "tall", onClose, footer, trailing, children }: {
  open: boolean; title: string; subtitle?: string; expand?: boolean; snap?: "minor" | "major" | "tall"; onClose: () => void; footer?: ReactNode; trailing?: ReactNode; children: ReactNode;
}) {
  const ref = useModal(open);
  const id = useId();
  return <dialog ref={ref} className={`app-ui app-modal app-sheet${footer ? " has-footer" : ""}`} data-snap={expand ? snap : undefined} aria-labelledby={id} onCancel={(event) => { event.preventDefault(); onClose(); }} onClick={(event) => { if (outside(event)) onClose(); }}>
    <div className="app-sheet-handle" aria-hidden="true" />
    <div className="app-modal-head"><h3 id={id}>{title}</h3><div className="app-sheet-head-tools">{trailing}<button type="button" className="app-ui app-button is-glass is-sm" onClick={onClose}>Close</button></div></div>
    {subtitle && <p className="app-label-sm">{subtitle}</p>}
    <div className="app-modal-body">{children}</div>
    {footer && <div className="app-sheet-footer">{footer}</div>}
  </dialog>;
}

export type AppDialogResult = "primary" | "secondary" | "dismissed";

/** stackActions always stacks the actions, secondary above primary. dismissible = false makes the dialog a required
 * decision: the backdrop and Escape do nothing and the only exits are the two actions. */
export function AppDialog({ open, title, message, confirmLabel, cancelLabel = "Cancel", confirmTone = "deep-space", stackActions = false, dismissible = true, onResult, onActionResult, fallbackFocus }: {
  open: boolean; title: string; message: string; confirmLabel: string; cancelLabel?: string; confirmTone?: Tone;
  stackActions?: boolean; dismissible?: boolean;
  onResult?: (confirmed: boolean) => void;
  onActionResult?: (result: AppDialogResult) => void;
  fallbackFocus?: HTMLElement | null;
}) {
  const ref = useModal(open, fallbackFocus);
  const id = useId();
  const description = useId();
  const finish = (result: AppDialogResult) => {
    onActionResult?.(result);
    onResult?.(result === "primary");
  };
  return <dialog ref={ref} className={`app-ui app-modal app-dialog${stackActions ? " is-stacked" : ""}`} aria-labelledby={id} aria-describedby={description} onCancel={(event) => { event.preventDefault(); if (dismissible) finish("dismissed"); }} onClick={(event) => { if (dismissible && outside(event)) finish("dismissed"); }}>
    <div className="app-modal-head"><h3 id={id}>{title}</h3></div>
    <div className="app-modal-body"><p id={description} className="app-body">{message}</p><div className="app-modal-actions">
      <AppButton variant="glass" wrapLabel onClick={() => finish("secondary")}>{cancelLabel}</AppButton>
      <AppButton tone={confirmTone} wrapLabel onClick={() => finish("primary")}>{confirmLabel}</AppButton>
    </div></div>
  </dialog>;
}
