# Phase 10: Current baseline and runtime consistency - Discussion Log

> Audit trail only. Downstream research, planning and execution use 10-CONTEXT.md.

**Date:** 2026-10-31
**Phase:** 10
**Areas discussed:** Returning to Astr and GPS recovery; changing place/date, loading and startup; partial or unavailable results.

The owner selected all three areas. Recommendations were accepted except where explicit follow-up changed presentation or added scope. Final decisions are recorded in CONTEXT.md.

## Returning to Astr and GPS recovery

### When should return reset manual place/date?

**Options presented:**

- After 5 minutes (recommended)
- After 1 minute
- After any actual background visit

**User choice and clarifications:** After five minutes away; shorter switches preserve shared manual selection. Permission prompts and in-app pickers remain exempt.

### What remains visible if current location cannot be resolved after reset?

**Options presented:**

- Keep labelled previous content and location-choice prompt (recommended)
- Hide previous content behind location-choice screen

**User choice and clarifications:** Keep previous content labelled with actual place/date while offering manual search and explicitly labelled last-known location. Do not present it as current-location results.

### Owner addition: GPS-off recovery and feedback components

**Options presented:**

- Owner supplied requirement

**User choice and clarifications:** Review/refine existing shared toast and larger dialog components under all design-system rules, with aligned React/Flutter implementations and documentation. When GPS is off, show a settings-guidance dialog with Ignore and Understood actions. Understood permits a reminder every 10 minutes while Astr is open and GPS remains off. Distinguish disabled GPS from permission denial and acquisition timeout; manual location selection stays available.

### How long should Ignore suppress GPS reminders?

**Options presented:**

- Until explicit current-location retry, across restarts (recommended)
- This session only
- Rest of day

**User choice and clarifications:** Persist across restarts until the user explicitly tries current location again.

### Should the reminder appear while Astr is open or only on current-location requests?

**Options presented:**

- While Astr is open
- Only on a current-location request

**User choice and clarifications:** While Astr is open.

### What if the reminder becomes due in the background?

**Options presented:**

- One overdue reminder on return (recommended)
- Wait another 10 minutes after return

**User choice and clarifications:** Show one reminder on return if GPS is still off; never stack missed reminders.

### More questions or next area?

**Options presented:**

- Move to changing place/date
- Discuss returning and GPS recovery further

**User choice and clarifications:** Move to changing place/date.

## Changing place or date

### Place/date transition

**Options presented:**

- Immediate selection and affected-value loading (recommended)
- Keep labelled old selection until ready

**User choice and clarifications:** Update selection immediately; replace affected old values with loading placeholders; keep independent content visible.

### Startup fade

**Options presented:**

- Readiness-driven fade (recommended)
- Fixed display duration

**User choice and clarifications:** Fade centred logo and Astr in heading font together on design-system deep-space gradient; follow actual readiness without artificial delay.

### Owner addition: loaders and splash

**Options presented:**

- Owner supplied requirement

**User choice and clarifications:** Remove current loading/startup Lotties. Ordinary loading uses design-system blue spinner. Startup uses simple rotating star icon and separate text while actual initialization runs; remove misleading Connecting to NASA copy. Custom branded icon loader beyond this simple startup star remains deferred.

### Startup status text

**Options presented:**

- Preparing your sky throughout (recommended)
- Messages tied to actual work

**User choice and clarifications:** Short messages tied to work actually running, e.g. Loading sky data and Finding your location only during those steps.

### Progressive results

**Options presented:**

- Independent results as ready (recommended)
- Wait for all requests

**User choice and clarifications:** Reveal independently valid results as ready; dependent results wait for their inputs.

### Owner clarification: transition placeholders

**Options presented:**

- Owner supplied requirement

**User choice and clarifications:** Never show old affected values under a new place/date. Show subtle skeleton/pulsing low-opacity placeholders that communicate loading; static equivalent for reduced motion.

### Routine refresh

**Options presented:**

- Keep usable values with freshness and Updating (initial recommendation, superseded in presentation)
- Placeholders on every refresh

**User choice and clarifications:** Initially selected keeping usable same-selection values with freshness/Updating; owner then explicitly removed stale badges and routine refreshing labels. Final decision: refresh quietly in background, retaining usable same-selection values without routine maintenance messaging; surface only material effects on user guidance. Preserve provenance internally and never misrepresent another place/time as current.

### Weather too old for guidance

**Options presented:**

- Inline explanation and Retry (recommended)
- Prominent screen-level notice

**User choice and clarifications:** Keep independent facts visible; withhold affected verdict; short inline plain-language message such as Weather unavailable for this time, with Retry. No technical stale badge.

### More questions or next area

**Options presented:**

- Move to partial or unavailable results
- Discuss loading and startup further

**User choice and clarifications:** Move to partial or unavailable results (user: y).

## Partial or unavailable results

### Where to explain missing inputs

**Options presented:**

- Local explanation (recommended)
- Overall message as well

**User choice and clarifications:** Show available facts normally; brief explanation only beside unavailable guidance; no overall partial-data banner.

### Recovery

**Options presented:**

- Quiet automatic recovery and Retry (recommended)
- Manual Retry only

**User choice and clarifications:** Automatically retry when appropriate, with Retry available; reveal recovered data quietly without popup or toast.

### Unsupported weather coverage

**Options presented:**

- Preserve selection and supported facts (recommended)
- Whole observing-summary unavailable

**User choice and clarifications:** Preserve selected place/date; show supported astronomy; explain missing weather beside affected guidance.

### Optional startup failures

**Options presented:**

- Open usable app (recommended)
- Acknowledge each optional failure on startup

**User choice and clarifications:** Open usable parts of app; explain optional-service failures in affected sections. Block startup only when initialization cannot truly continue.

### More questions or area complete

**Options presented:**

- This area is complete
- Discuss further

**User choice and clarifications:** Complete.

## Final clarifications

- The owner explicitly added toast/dialog refinement and loading/startup Lottie replacement to this phase. Startup includes the simple star spinner now; the more elaborate custom loader remains deferred.
- Routine freshness/Updating labels were initially recommended and accepted, then explicitly rejected by the owner: final presentation keeps routine refresh in the background and explains only material effects. Provenance and truthful selected-input handling remain required.
- All areas were marked complete; the owner explicitly instructed “write the context.”

## Agent’s Discretion

Exact token-compliant composition, animation timing, accessible loading semantics, concise copy and technical decomposition; no new design system or fabricated startup work.

## Deferred Ideas

- Future accelerometer or other sensor-setting prompts; no sensor implementation in Phase 10.
- Elaborate custom branded icon animation beyond the agreed simple startup star spinner.

## Workflow completion

Planning artifacts remain uncommitted: repo instructions prohibit staging .planning and commit_docs is false. This discussion made no app or website implementation changes and ran no implementation tests/builds/screenshots.
