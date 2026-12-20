"use client";

import { useState } from "react";
import "./app-ui.css";
import { AppChoiceGroup, AppPill, AppReadout, AppReadoutGrid } from "./app-foundations";
import { ISS_PLACEHOLDER, assertIssVectors, evaluateCase, type IssCase, type IssVectors } from "@/lib/astr-iss-visibility";
import vectors from "@content/source/test/fixtures/ephemeris/iss_visibility.json";

/**
 * The Planets and the sky page's executable ISS example (Phase 17, ISS-03): one pass with what can be said about seeing
 * it. It composes components that already exist (the glass card, the readout and the info pill) and adds no component.
 * The values are computed here by the TypeScript port from made-up inputs; the Flutter twin is
 * content/flutter/iss_visibility_example.dart.
 */
const ISS = vectors as unknown as IssVectors;
assertIssVectors(ISS);

/** One pass as a card. */
export function AppIssPassExample({ passCase }: { passCase: IssCase }) {
  const { reading } = evaluateCase(passCase);
  return <div className="app-ui app-card is-conditions" role="group" aria-label={`International Space Station, ${passCase.label}`}>
    <div>
      <div className="app-heading">International Space Station</div>
      <div className="app-label-sm">{passCase.label}</div>
    </div>
    <AppReadoutGrid>
      {reading.values.map((cell) => <AppReadout key={cell.label} label={cell.label} value={cell.value ?? undefined} state={cell.value === null ? "unavailable" : "data"} placeholder={ISS_PLACEHOLDER} />)}
    </AppReadoutGrid>
    <div className="app-times-note"><AppPill text={reading.note} quiet info /></div>
  </div>;
}

const SHOWN = ISS.cases.filter((c) => c.show);

/** The live playground: pick a case. */
export function AppIssVisibilityPlayground() {
  const [key, setKey] = useState(SHOWN[0].key);
  const passCase = SHOWN.find((c) => c.key === key) ?? SHOWN[0];
  return <div className="app-ui app-stage is-column">
    <AppChoiceGroup label="Pass" choices={SHOWN.map((c) => ({ value: c.key, label: c.label }))} selected={key} onSelected={setKey} />
    <AppIssPassExample passCase={passCase} />
  </div>;
}
