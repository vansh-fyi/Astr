"use client";

import { useEffect, useId, useState } from "react";
import "./app-ui.css";
import { AppBusyAction, AppStatus } from "./app-feedback";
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
  availability: "available" | "unavailable";
  /** `provenance.release`; absent when the bundled seed answers. */
  release?: string;
  /** `FailureReason`; only offline changes the card. */
  reason?: "offline";
  object?: { name: string; id: string; type: string; magnitude: number };
};

export type CatalogueCase = { key: string; label: string; envelope: CatalogueEnvelope };

const SIRIUS = { name: "Sirius", id: "1GMVV6V4PFJQB", type: "Star", magnitude: -1.46 };

/** Every outcome the page documents, in the order of its table. */
export const CATALOGUE_CASES: CatalogueCase[] = [
  { key: "retained-offline", label: "Offline, retained", envelope: { availability: "available", release: CATALOGUE_RELEASE, reason: "offline", object: SIRIUS } },
];

export type CatalogueNote = { text: string; retryLabel?: string };

/** The one plain line that says why the card is not simply current, and the Retry beside it; undefined when there is nothing to say. */
export function catalogueNote(envelope: CatalogueEnvelope): CatalogueNote | undefined {
  const shown = envelope.release === undefined ? "Showing the bundled catalogue" : `Showing release ${envelope.release}`;
  if (envelope.reason === "offline") return { text: `Offline · ${shown}`, retryLabel: "Retry" };
  return undefined;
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
  if (!object) return <AppStatus kind="unavailable" title="Catalogue unavailable" />;
  const note = catalogueNote(envelope);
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
