"use client";

import { useState } from "react";
import "./app-ui.css";
import { AppChoiceGroup, AppPill, AppReadout, AppReadoutGrid } from "./app-foundations";
import { assertObservingVectors, observe, type ObservingCase, type ObservingVectors } from "@/lib/astr-observing-family";
import vectors from "@content/source/docs/data/observing-family-vectors.json";

/**
 * The Planets and the sky page's executable example (Phase 16, CAT-07): one object of a family, with what is computed
 * for it or the one reason nothing is. It composes components that already exist (the glass card, the readout and the
 * info pill) and adds no component. The values are computed here by the TypeScript port from the app's public vectors;
 * the Flutter twin is content/flutter/observing_family_example.dart.
 */
const OBSERVING = vectors as unknown as ObservingVectors;
assertObservingVectors(OBSERVING);

/** What every unavailable cell shows. */
export const OBSERVING_PLACEHOLDER = "--:--";

/** One object's card. Its name and identifier stay whatever the reading says. */
export function AppObservingFamilyExample({ observingCase }: { observingCase: ObservingCase }) {
  const { name, identifier, inputs } = observingCase;
  const { reading } = observe(observingCase);
  return <div className="app-ui app-card is-conditions" role="group" aria-label={name}>
    <div>
      <div className="app-heading">{name}</div>
      <div className="app-label-sm">{identifier}</div>
      <div className="app-label-sm">{inputs}</div>
    </div>
    <AppReadoutGrid>
      {reading.values.map((cell) => <AppReadout key={cell.label} label={cell.label} value={cell.value ?? undefined} state={cell.value === null ? "unavailable" : "data"} placeholder={OBSERVING_PLACEHOLDER} />)}
    </AppReadoutGrid>
    {reading.note && <div className="app-times-note"><AppPill text={reading.note} quiet info /></div>}
  </div>;
}

/** The live playground: pick a case. `group` limits the choices to one group of the vectors. */
export function AppObservingFamilyPlayground({ group }: { group?: string }) {
  const cases = OBSERVING.cases.filter((c) => group === undefined || c.group === group);
  const [key, setKey] = useState(cases[0].key);
  const observingCase = cases.find((c) => c.key === key) ?? cases[0];
  return <div className="app-ui app-stage is-column">
    <AppChoiceGroup label="Object family" choices={cases.map((c) => ({ value: c.key, label: c.label }))} selected={key} onSelected={setKey} />
    <AppObservingFamilyExample observingCase={observingCase} />
  </div>;
}
