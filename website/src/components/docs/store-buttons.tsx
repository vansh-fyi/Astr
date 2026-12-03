"use client";

import { useId, useRef } from "react";
import { AppIconTile } from "@/components/app/app-icons";
import "./store-buttons.css";

/* Store and Ko-fi badges: the layout of the official badges (logo left, a small line over a large one, or one line for
 * Ko-fi), drawn as Astr glass buttons in Astr's stops and Satoshi. Hard-coded on purpose: a one-off for the docs
 * outline, not part of the design system. */

/** The Apple logo (Simple Icons, CC0). */
function AppleLogo() {
  return (
    <svg className="docs-brand-logo" viewBox="0 0 24 24" aria-hidden="true">
      <path className="is-ink" d="M12.152 6.896c-.948 0-2.415-1.078-3.960-1.040-2.040.027-3.910 1.183-4.961 3.014-2.117 3.675-.546 9.103 1.519 12.090 1.013 1.454 2.208 3.090 3.792 3.039 1.520-.065 2.090-.987 3.935-.987 1.831 0 2.350.987 3.960.948 1.637-.026 2.676-1.480 3.676-2.948 1.156-1.688 1.636-3.325 1.662-3.415-.039-.013-3.182-1.221-3.220-4.857-.026-3.040 2.480-4.494 2.597-4.559-1.429-2.090-3.623-2.324-4.390-2.376-2-.156-3.675 1.090-4.610 1.090zM15.530 3.830c.843-1.012 1.400-2.427 1.245-3.830-1.207.052-2.662.805-3.532 1.818-.780.896-1.454 2.338-1.273 3.714 1.338.104 2.715-.688 3.559-1.701" />
    </svg>
  );
}

/** The Google Play logo's own outline (Simple Icons, CC0), its four faces recoloured: deep space for blue, aurora green
 * for green, sodium airglow for yellow, oxygen airglow for red. */
function PlayLogo() {
  return (
    <svg className="docs-brand-logo" viewBox="0 0 24 24" aria-hidden="true">
      <path className="is-deep-space" d="M1.337.924a1.486 1.486 0 0 0-.112.568v21.017c0 .217.045.419.124.600l11.155-11.087L1.337.924z" />
      <path className="is-aurora-green" d="m13.544 10.989 3.258-3.238L3.450.195a1.466 1.466 0 0 0-.946-.179l11.040 10.973z" />
      <path className="is-sodium-airglow" d="m22.018 13.298-3.919 2.218-3.515-3.493 3.543-3.521 3.891 2.202a1.490 1.490 0 0 1 0 2.594z" />
      <path className="is-oxygen-airglow" d="m13.544 13.056-11 10.933c.298.036.612-.016.906-.183l13.324-7.540-3.230-3.210z" />
    </svg>
  );
}

/** Ko-fi's cup: a cup with a heart on it, the cup in ink-light space grey and the heart in oxygen airglow. */
function CupLogo() {
  return (
    <svg className="docs-brand-logo" viewBox="0 0 24 24" aria-hidden="true">
      <path className="is-ink" d="M2 5h15v9a5 5 0 0 1-5 5H7a5 5 0 0 1-5-5V5Zm15 2h1.500a3.500 3.500 0 0 1 0 7H17v-2h1.500a1.500 1.500 0 0 0 0-3H17V7Z" />
      <path className="is-oxygen-airglow" d="m9.500 15.500-3.200-3a2 2 0 0 1 3.200-2.400 2 2 0 0 1 3.200 2.400Z" />
    </svg>
  );
}

const KOFI = "https://ko-fi.com/vanshgrover";

/** The Coming soon popup the store links open while Astr is not in the stores. The cross closes it. */
function useComingSoon() {
  const dialog = useRef<HTMLDialogElement>(null);
  const title = useId();
  const open = () => dialog.current?.showModal();
  const close = () => dialog.current?.close();
  const popup = (
    <dialog
      ref={dialog}
      className="app-ui app-modal app-dialog"
      aria-labelledby={title}
      onClick={(event) => { if (event.target === event.currentTarget) close(); }}
    >
      <div className="app-modal-head">
        <h3 id={title}>Coming soon</h3>
        <AppIconTile glyph="close" tone="space-grey" size="sm" label="Close" onClick={close} />
      </div>
      <div className="app-modal-body"><p className="app-body">Astr is not in the stores yet.</p></div>
    </dialog>
  );
  return { open, popup };
}

/** The store badges and the Ko-fi badge under the page outline (desktop). */
export function StoreButtons() {
  const { open, popup } = useComingSoon();
  return (
    <div className="docs-outline-actions">
      <button type="button" className="app-ui app-button is-glass is-rounded docs-badge" style={{ ["--tone" as string]: "var(--color-space-grey-300)" }} onClick={open}>
        <AppleLogo />
        <span><small>Download on the</small><strong>App Store</strong></span>
      </button>
      <button type="button" className="app-ui app-button is-glass is-rounded docs-badge" style={{ ["--tone" as string]: "var(--color-deep-space-200)" }} onClick={open}>
        <PlayLogo />
        <span><small>GET IT ON</small><strong>Google Play</strong></span>
      </button>
      <a className="app-ui app-button is-glass is-rounded docs-badge" style={{ ["--tone" as string]: "var(--color-oxygen-airglow-400)" }} href={KOFI} target="_blank" rel="noopener noreferrer">
        <CupLogo />
        <span><strong>Buy me a coffee</strong></span>
      </a>
      {popup}
    </div>
  );
}

/** The App Store and Google Play tiles in the phone header. Raw glass tiles, since the logos are not system glyphs. */
export function StoreTiles() {
  const { open, popup } = useComingSoon();
  return (
    <>
      <button type="button" className="app-ui app-tile" style={{ ["--tone" as string]: "var(--color-space-grey-300)" }} aria-label="Download on the App Store" onClick={open}>
        <AppleLogo />
      </button>
      <button type="button" className="app-ui app-tile" style={{ ["--tone" as string]: "var(--color-deep-space-200)" }} aria-label="Get it on Google Play" onClick={open}>
        <PlayLogo />
      </button>
      {popup}
    </>
  );
}

/** The floating Support me button on phones, bottom right. */
export function KofiFab() {
  return (
    <a className="app-ui app-button is-glass docs-kofi-fab" style={{ ["--tone" as string]: "var(--color-oxygen-airglow-400)" }} href={KOFI} target="_blank" rel="noopener noreferrer">
      <CupLogo />
      Support me
    </a>
  );
}
