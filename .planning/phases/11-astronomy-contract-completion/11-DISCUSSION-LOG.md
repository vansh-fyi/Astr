# Phase 11 · Astronomy contract completion discussion log

**Date** 2026-12-02

The owner selected all four topics and approved saving the context. The decisions for planning are in `11-CONTEXT.md`.

## Event outcomes

| Decision | Options considered | Owner’s choice |
| --- | --- | --- |
| How should confirmed event absence read in the selected local date's event row? | Show the reason in the row / Summarize above the rows / Show only event absence | Show the reason in the row. Use “No rise today” or “No set today” as appropriate. Use “Stays above the horizon” or “Stays below the horizon” when confirmed for the entire day. |
| How should unsupported dates and calculation failures appear? | Keep valid data visible / Use one section-level message | Keep valid data visible. Show local “Date not supported” for unsupported dates. Offer Retry only for a recoverable calculation failure. |
| What should a successful trajectory show when the object stays above or below the horizon? | Keep the curve / Show a horizon status in place of the graph | Keep the valid altitude curve, omit absent event markers, and keep the reason in the event row. |
| How should the missing event read when only one crossing occurs? | Keep the real time and date-specific absence / Show the known time alone | Keep the real time and date-specific absence. Adjust “today” wording for other selected dates. |

## Horizon convention

| Decision | Options considered | Owner’s choice |
| --- | --- | --- |
| Which standard event thresholds should Astr adopt? | Adopt the documented thresholds / Use geometric horizon crossings | Adopt documented Sun and Moon upper-limb thresholds and the standard point-source threshold for planets and stars. |
| Should existing graphs keep geometric altitude? | Keep geometric altitude / Use standard refracted altitude | Keep geometric altitude and document why a rise or set can occur below 0° on those curves. |
| Where should Astr explain the convention? | Science and graph documentation / Include a compact in-app explanation | Explain it on the relevant science and graph documentation pages. Keep the existing graph layout. |
| Should a touch without crossing produce an event? | Report only crossings / Report a separate horizon touch | Report only crossings. A touch alone creates no rise/set time or marker. |

## Observer height

| Decision | Options considered | Owner’s choice |
| --- | --- | --- |
| Should ordinary astronomy calculate when verified ellipsoidal height is missing? | Use a documented fallback / Require a verified height | Use a documented fallback of 0 m on WGS84 where references show it meets the accuracy target. |
| Where should the fallback be visible? | Science documentation / Show it on each affected result | Record fallback provenance and explain it in the science documentation. No extra ordinary-view status message. |
| Should verified ellipsoidal height apply to all site-dependent astronomy? | Use it consistently / Keep a common 0 m model | Yes. Apply the same verified height to events and trajectories for the shared observer. |
| How should missing verified height appear outside the qualified fallback limits? | Show local unavailability / Display an explicitly unqualified estimate | Explain the affected result is unavailable because it needs verified height, and keep independently supported astronomy visible. |

## Time and date support

| Decision | Options considered | Owner’s choice |
| --- | --- | --- |
| Use UTC as the approximation for Earth rotation where verified? | Keep the verified approximation / Require measured Earth orientation | Keep the verified approximation. Document its accuracy limits and retain offline operation without a live Earth-orientation feed. |
| What should happen if the bundled UTC-to-TAI offset is unverified for the date? | Show “Date not supported” / Show a tentative estimate | Show local “Date not supported”, preserve the selected date and independent content, and extend support when verified time data ships. |
| What if time coverage ends during the selected night? | Require full coverage for whole-night claims / Show a shortened night | Require full coverage for whole-night claims. Mark those results unsupported and retain independently valid facts or instants. |
| Should astronomy date limits restrict the shared calendar? | Keep date selection independent / Restrict the calendar to astronomy coverage | Keep date selection independent. Apply astronomy coverage only where its results appear. Other features can use the selected date within their coverage. |

## Deferred ideas

None raised during the discussion.
