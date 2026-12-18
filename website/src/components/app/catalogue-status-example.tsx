"use client";

import { useEffect, useId, useState } from "react";
import "./app-ui.css";
import { AppBusyAction, AppStatus, type StatusKind } from "./app-feedback";
import { AppChoiceGroup, AppPill, AppReadout, AppReadoutGrid } from "./app-foundations";
import { TIME } from "./tokens";

/**
 * The Catalogue lookup page's executable example (Phase 15, CAT-05 and CAT-06): one object's detail when the network
 * cannot give what was asked. It composes components that already exist (the glass card, the readout, the info pill and
 * the busy action) and adds no component. The envelope is the web twin of the app's `DataEnvelope`, and the words are the
 * ones `catalogueNote` in content/flutter/catalogue_status_example.dart builds; the Flutter widget test checks that each
 * lead appears here.
 *
 * Every release named here is the synthetic fixture release, never a real catalogue.
 */
export const CATALOGUE_RELEASE = "fixture-2026-12-18.1";

/** A `DataEnvelope` of one catalogue object, reduced to what the card reads. */
export type CatalogueEnvelope = {
  availability: "available" | "stale" | "missingCoverage" | "confirmedAbsence" | "unavailable";
  /** `provenance.release`; absent when the bundled seed answers. */
  release?: string;
  reason?: "offline";
  object?: { name: string; id: string; type: string; magnitude: number };
};

export type CatalogueCase = {
  key: string;
  label: string;
  envelope: CatalogueEnvelope;
  updateFailure?: "sourceFailed" | "hashMismatch" | "clientIncompatible" | "lowDisk";
  locallyRetained?: boolean;
  evictedObjectName?: string;
};

const SIRIUS = { name: "Sirius", id: "1GMVV6V4PFJQB", type: "Star", magnitude: -1.46 };
const PACK_OBJECT = { name: "Fixture Pack Object", id: "1FXTPACK00001", type: "Galaxy", magnitude: 11.5 };
const PRIOR = { availability: "available", release: CATALOGUE_RELEASE, object: SIRIUS } as const;

/** Every outcome the page documents, in the order of its table. */
export const CATALOGUE_CASES: CatalogueCase[] = [
  { key: "retained-offline", label: "Offline, retained", envelope: { ...PRIOR, reason: "offline" } },
  { key: "stale-release", label: "Prior release", envelope: { ...PRIOR, availability: "stale" } },
  { key: "interrupted", label: "Interrupted", envelope: PRIOR, updateFailure: "sourceFailed" },
  { key: "corrupt", label: "Unverified update", envelope: PRIOR, updateFailure: "hashMismatch" },
  { key: "incompatible", label: "Incompatible", envelope: PRIOR, updateFailure: "clientIncompatible" },
  { key: "low-space", label: "Low space", envelope: PRIOR, updateFailure: "lowDisk" },
  { key: "missing-coverage", label: "Missing coverage", envelope: { availability: "missingCoverage", release: CATALOGUE_RELEASE } },
  { key: "confirmed-absence", label: "Confirmed absence", envelope: { availability: "confirmedAbsence" } },
  { key: "locally-retained", label: "Saved detail", envelope: { ...PRIOR, object: PACK_OBJECT }, locallyRetained: true },
  { key: "evicted", label: "Evicted detail", envelope: { availability: "unavailable", reason: "offline" }, evictedObjectName: PACK_OBJECT.name },
];

export type CatalogueNote = { text: string; retryLabel?: string };

/** The one plain line that says why the card is not simply current, and the Retry beside it; undefined when there is nothing to say. */
export function catalogueNote({ envelope, updateFailure, locallyRetained }: CatalogueCase): CatalogueNote | undefined {
  const shown = envelope.release === undefined ? "Showing the bundled catalogue" : `Showing release ${envelope.release}`;
  switch (updateFailure) {
    case "clientIncompatible": return { text: `Update needs a newer app · ${shown}` };
    case "lowDisk": return { text: `Free space to update · ${shown}` };
    case "sourceFailed": return { text: `Update interrupted · ${shown}`, retryLabel: "Retry" };
    case "hashMismatch": return { text: `Update could not be verified · ${shown}`, retryLabel: "Retry" };
  }
  if (envelope.availability === "stale") return { text: `Update pending · ${shown}`, retryLabel: "Retry" };
  if (envelope.reason === "offline") return { text: `Offline · ${shown}`, retryLabel: "Retry" };
  if (locallyRetained) return { text: `Detail saved on this device · ${shown}` };
  return undefined;
}

function catalogueStatus({ envelope, evictedObjectName }: CatalogueCase): {
  kind: StatusKind; title: string; detail?: string; actionLabel?: string;
} {
  if (evictedObjectName) return {
    kind: "offline",
    title: `${evictedObjectName} detail cleared`,
    detail: "You can still find it in search. Reconnect to fetch its detail.",
    actionLabel: "Retry",
  };
  if (envelope.availability === "confirmedAbsence") return {
    kind: "empty", title: "Object not found", detail: "A complete catalogue lookup confirmed the absence.",
  };
  if (envelope.availability === "missingCoverage") return {
    kind: "offline",
    title: "Detail unavailable offline",
    detail: envelope.release === undefined
      ? "The on-device catalogue does not cover this detail."
      : `Release ${envelope.release} does not cover this detail on this device.`,
  };
  return { kind: "unavailable", title: "Catalogue unavailable" };
}

/**
 * One catalogue object's detail card. A usable payload always keeps showing, with its release in the one note. A pressed
 * Retry is the card's own Loading variant (the spinner in every cell, no note, no Retry) for TIME.f144, a stand-in for the
 * answer, then the state returns so it can be pressed again.
 */
export function AppCatalogueStatusExample({ scenario }: { scenario: CatalogueCase }) {
  const [busy, setBusy] = useState(false);
  const noteId = useId();
  useEffect(() => {
    if (!busy) return;
    const reply = window.setTimeout(() => setBusy(false), TIME.f144);
    return () => window.clearTimeout(reply);
  }, [busy]);
  const { envelope } = scenario;
  const { object } = envelope;
  if (!object) {
    const status = catalogueStatus(scenario);
    return <AppStatus {...status} actionBusy={busy} onAction={status.actionLabel ? () => setBusy(true) : undefined} />;
  }
  const note = catalogueNote(scenario);
  const state = busy ? "loading" : "data";
  return <div className="app-ui app-card is-conditions" role="group" aria-label={object.name}>
    <div>
      <div className="app-heading">{object.name}</div>
      <div className="app-label-sm">{object.id}</div>
    </div>
    <AppReadoutGrid>
      <AppReadout label="MAGNITUDE" state={state} value={object.magnitude.toFixed(2)} />
      <AppReadout label="TYPE" state={state} value={object.type} />
    </AppReadoutGrid>
    {note && state === "data" && (
      <div className="app-times-note">
        <AppPill id={noteId} text={note.text} quiet info />
        {note.retryLabel && <AppBusyAction label={note.retryLabel} icon="replay" onClick={() => setBusy(true)} describedBy={noteId} />}
      </div>
    )}
  </div>;
}

/** The live playground: pick an outcome and press its Retry. */
export function AppCatalogueStatusPlayground() {
  const [key, setKey] = useState(CATALOGUE_CASES[0].key);
  const scenario = CATALOGUE_CASES.find((c) => c.key === key) ?? CATALOGUE_CASES[0];
  return <div className="app-ui app-stage is-column">
    <AppChoiceGroup label="Catalogue outcome" scroll choices={CATALOGUE_CASES.map((c) => ({ value: c.key, label: c.label }))} selected={key} onSelected={setKey} />
    <AppCatalogueStatusExample key={key} scenario={scenario} />
  </div>;
}
