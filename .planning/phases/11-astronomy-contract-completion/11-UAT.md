---
status: complete
phase: 11-astronomy-contract-completion
source: [11-01-SUMMARY.md, 11-02-SUMMARY.md, 11-03-SUMMARY.md, 11-04-SUMMARY.md, 11-05-SUMMARY.md, 11-06-SUMMARY.md, 11-07-SUMMARY.md, 11-08-SUMMARY.md, 11-09-SUMMARY.md, 11-10-SUMMARY.md, 11-11-SUMMARY.md, 11-12-SUMMARY.md, 11-13-SUMMARY.md, 11-14-SUMMARY.md]
started: 2026-12-06T10:50:37Z
updated: 2026-12-06T12:14:21.904Z
---

## Current Test

[testing complete]

## Tests

### 1. Home Moon rise/set cells and Retry (11-04 D5)
expected: On Home in the app, moonrise/moonset cells show times when known; a missing or unresolved value shows --:-- with one (i) pill below in short plain words; only a recoverable failure shows Retry beside the pill (even gap), which shows busy once and recovers quietly. Fits in Red Mode; VoiceOver/TalkBack reads cell and pill sensibly.
result: pass

### 2. Object detail RISES/SETS and celestial sheet TRANSIT/SET (11-05 D5)
expected: Open an object (e.g. Moon or Sirius) — RISES/SETS cells show times, or --:-- plus one pill; "no rise/set today" reads as plain words, not an error. The celestial sheet TRANSIT/SET row behaves the same. Retry appears only for recoverable failures and shows "Loading" while it runs. Looks right in Red Mode, with a screen reader, and at 200% text size.
result: pass

### 3. Forecast Moon phase limits (11-06 D6)
expected: In Forecast, pick a date the Moon calculation does not support — the Moon value shows --% with one pill and no Retry; the weather and the row order stay. Rows keep f8 spacing. Looks right in Red Mode, with reduced motion, with a screen reader, and at 200% text size (pill wraps, nothing clipped).
result: pass

### 4. Object detail visibility graph (11-12)
expected: Open an object (e.g. Jupiter). The graph shows the object's curve as soon as it is ready; clouds, Moon layer and a certified moonrise marker appear independently. An unsupported date (e.g. past the March cutoff), missing height, polar day, or an empty plot each show their own status in the frame with no Retry; a recoverable failure shows Retry, then the Loading variant. A missing Moon layer is named in one pill. Readable in Red Mode at large text.
result: pass

### 5. Celestial sheet RISE AND SET and Moon card (11-09 D5)
expected: The celestial sheet's RISE AND SET shows times in the place's time zone; loading cells pulse, then fill. On Home, the Moon card (fixed 144×165) keeps the phase even when moon events are unsupported or failed; its loading pulse stops under reduced motion; a new moon looks dimmed. Fits at 200% text, in Red Mode, and reads well with a screen reader.
result: pass

### 6. Night plot on the sheet (11-10 D5)
expected: The night plot keeps its frame for every outcome. No night, unsupported, or failed nights show their own pill and spoken words in the empty frame; Retry only for a recoverable failure. A certified moonrise marker sits at its time without moving the curve or axes. At 200% text on a narrow phone, the pill and Retry wrap under the fixed frame. Looks right in Red Mode and with a screen reader.
result: pass
note: "Owner changes made during UAT (6 Dec 2026): Visibility legend on the title row, one line, f13 apart; celestial sheet loses its RISE AND SET header and TIMEZONE readout."

### 7. Home hero words and Retry for astronomy limits (11-11 D4)
expected: When the night can't be worked out (unsupported date, height needed, calculation failed), the Home hero shows a short plain line in its notes slot explaining why, with Retry only when the failure is recoverable. The wording reads naturally to you on device.
result: pass

### 8. Website science pages: domains, error bounds, sources (11-13 D3)
expected: On the website, astronomy-replacement, runtime-contracts, "Planets and the sky" and NOTICE state the same supported date ranges, error bounds, data sources and limitations, and the wording is accurate and readable to you.
result: pass
source: claude-checked (owner asked Claude to check)
note: "Ranges, heights, bounds, sources and limitations agree across all four pages and with code constants. Minor: planets-sky Method table mixes undated 2026-10-12 checkpoint rows (180 cases 8.8 arcsec; 72 windows 0.15 s) with Phase 11 numbers; NOTICE lists DE440 under planned sources while DE442s ships."

### 9. App visual check across Red Mode, reduced motion, keyboard, screen reader (11-13 D4)
expected: Running the app past the location prompt, the phase 11 screens (Home, Forecast, Object detail, celestial sheet) look right in Red Mode, respect reduced motion, and are usable with keyboard focus and VoiceOver/TalkBack.
result: pass
note: "Owner changes during UAT (6 Dec 2026): screen header 34 above / 21 below, centred title, controls on the 21 margin; tab screens scroll the header away with Objects chips pinned; shell clips pages at the nav bar bottom edge."

### 10. Website typed night / fixed-direction / curve / retry docs (11-14 D5)
expected: runtime-contracts, astronomy-replacement and "Planets and the sky" describe the typed night, fixed-direction events, curves and kernel retry clearly; source excerpts match the code; desktop and narrow layouts look right.
result: pass
source: claude-checked (owner asked Claude to check)
note: "All four contracts described consistently in runtime-contracts, astronomy-replacement and planets-sky; code matches (15-min samples, end sample, -34 arcmin, unsupported/height/invalid answered before kernel load, recoverable load clears only its memo, FormatException memoised). Source copies match (94). Rendered page checked at 1440 and 520 via headless Chrome; tables stack cleanly at narrow width."

### 11. [11-01] The actual bundled JPL adapter reproduces all ten supported target directions within the position budget.
expected: The actual bundled JPL adapter reproduces all ten supported target directions within the position budget.
result: pass
source: automated
coverage_id: 11-01-D1

### 12. [11-01] The offline reference distinguishes measured rotation, forecast rotation, verified height and the 0 m fallback.
expected: The offline reference distinguishes measured rotation, forecast rotation, verified height and the 0 m fallback.
result: pass
source: automated
coverage_id: 11-01-D2

### 13. [11-02] A strict pair inside one former scan step is recovered and a certified rise survives a disjoint invalid span.
expected: A strict pair inside one former scan step is recovered and a certified rise survives a disjoint invalid span.
result: pass
source: automated
coverage_id: 11-02-D1

### 14. [11-02] The independent CSPICE matrix reproduces event topology for named targets, a fixed direction, and observer-local windows.
expected: The independent CSPICE matrix reproduces event topology for named targets, a fixed direction, and observer-local windows.
result: pass
source: automated
coverage_id: 11-02-D2

### 15. [11-03] Certified crossings survive disjoint failures and clipped coverage, with typed uncertainty for affected slots.
expected: Certified crossings survive disjoint failures and clipped coverage, with typed uncertainty for affected slots.
result: pass
source: automated
coverage_id: 11-03-D1

### 16. [11-03] The active provider preserves qualified height, target IDs, supported times and independent event membership.
expected: The active provider preserves qualified height, target IDs, supported times and independent event membership.
result: pass
source: automated
coverage_id: 11-03-D2

### 17. [11-04] Certified rise stays beside an explicitly indeterminate set on the real Home route (production JPL adapter); a fully certified missing set reads as confirmed absence
expected: Certified rise stays beside an explicitly indeterminate set on the real Home route (production JPL adapter); a fully certified missing set reads as confirmed absence
result: pass
source: automated
coverage_id: 11-04-D1

### 18. [11-04] Unsupported date, verified height, whole-operation failure and mixed outcomes keep the four cells with one note; independent facts, weather and selected date stay
expected: Unsupported date, verified height, whole-operation failure and mixed outcomes keep the four cells with one note; independent facts, weather and selected date stay
result: pass
source: automated
coverage_id: 11-04-D2

### 19. [11-04] Recoverable failure: one Retry beside the pill, busy and single-activation, re-reads the kernel for the same key, recovers quietly; deterministic outcomes have no Retry
expected: Recoverable failure: one Retry beside the pill, busy and single-activation, re-reads the kernel for the same key, recovers quietly; deterministic outcomes have no Retry
result: pass
source: automated
coverage_id: 11-04-D3

### 20. [11-04] Superseded place, date and effective height: pending at once, late replies dropped
expected: Superseded place, date and effective height: pending at once, late replies dropped
result: pass
source: automated
coverage_id: 11-04-D4

### 21. [11-05] Typed object day on the production route: Tokyo moonrise with confirmed absent moonset, Sirius rising twice in London's civil day at -34', a certified sunrise beside an unresolved span, a date past the qualified range
expected: Typed object day on the production route: Tokyo moonrise with confirmed absent moonset, Sirius rising twice in London's civil day at -34', a certified sunrise beside an unresolved span, a date past the qualified range
result: pass
source: automated
coverage_id: 11-05-D1

### 22. [11-05] Detail RISES/SETS: times, loading, indeterminate vs confirmed absence, whole day, unsupported, height, recoverable Retry showing Loading, final failure, no sky position, new place, 200% text
expected: Detail RISES/SETS: times, loading, indeterminate vs confirmed absence, whole day, unsupported, height, recoverable Retry showing Loading, final failure, no sky position, new place, 200% text
result: pass
source: automated
coverage_id: 11-05-D2

### 23. [11-05] Task 2: wrong site/date/target rejected, date race, changed-key race on the detail and the list row with an indeterminate sibling
expected: Task 2: wrong site/date/target rejected, date race, changed-key race on the detail and the list row with an indeterminate sibling
result: pass
source: automated
coverage_id: 11-05-D3

### 24. [11-05] Celestial sheet TRANSIT/SET: --:-- plus one pill, absence in plain words, Retry only when recoverable, Loading while it runs
expected: Celestial sheet TRANSIT/SET: --:-- plus one pill, absence in plain words, Retry only when recoverable, Loading while it runs
result: pass
source: automated
coverage_id: 11-05-D4

### 25. [11-06] Typed Moon phase limits in ForecastRepository (unsupported, recoverable vs lasting calculation failure) with independent weather kept
expected: Typed Moon phase limits in ForecastRepository (unsupported, recoverable vs lasting calculation failure) with independent weather kept
result: pass
source: automated
coverage_id: 11-06-D1

### 26. [11-06] Unsupported Moon date through the normal Forecast path keeps selection, covered weather and row order, shows --% plus one pill, no Retry
expected: Unsupported Moon date through the normal Forecast path keeps selection, covered weather and row order, shows --% plus one pill, no Retry
result: pass
source: automated
coverage_id: 11-06-D2

### 27. [11-06] Recoverable Moon failure: one shared Retry, spinner alone in flight, rows keep facts, quiet recovery
expected: Recoverable Moon failure: one shared Retry, spinner alone in flight, rows keep facts, quiet recovery
result: pass
source: automated
coverage_id: 11-06-D3

### 28. [11-06] Changed date replaces only superseded facts; zero/one/several facts keep row order, f8 spacing and one pill each; 200% narrow wrapping
expected: Changed date replaces only superseded facts; zero/one/several facts keep row order, f8 spacing and one pill each; 200% narrow wrapping
result: pass
source: automated
coverage_id: 11-06-D4

### 29. [11-06] Website Status Forecast cases and Pill adoption docs, source-backed, all site gates green
expected: Website Status Forecast cases and Pill adoption docs, source-backed, all site gates green
result: pass
source: automated
coverage_id: 11-06-D5

### 30. [11-07] One typed observing interface and one provider identity on the existing JPL adapter; the retired coordinate-only methods are gone
expected: One typed observing interface and one provider identity on the existing JPL adapter; the retired coordinate-only methods are gone
result: pass
source: automated
coverage_id: 11-07-D1

### 31. [11-07] Object detail route on the default provider seam: an unsupported or failed Moon marker keeps its own cause and never removes the required geometric plot or reads as no moonrise
expected: Object detail route on the default provider seam: an unsupported or failed Moon marker keeps its own cause and never removes the required geometric plot or reads as no moonrise
result: pass
source: automated
coverage_id: 11-07-D2

### 32. [11-07] Startup loads the kernel through the same typed provider the astronomy callers read, with no second JPL instance
expected: Startup loads the kernel through the same typed provider the astronomy callers read, with no second JPL instance
result: pass
source: automated
coverage_id: 11-07-D3

### 33. [11-07] Typed-only test doubles and regenerated mocks; legacy adapter tests moved to the typed operations
expected: Typed-only test doubles and regenerated mocks; legacy adapter tests moved to the typed operations
result: pass
source: automated
coverage_id: 11-07-D4

### 34. [11-07] Bundled kernel identity (asset, SHA-256, size) and NAIF target mapping unchanged; Swiss still absent
expected: Bundled kernel identity (asset, SHA-256, size) and NAIF target mapping unchanged; Swiss still absent
result: pass
source: automated
coverage_id: 11-07-D5

### 35. [11-07] Runtime contract and the Planets and the sky page describe and quote the final interface and provider
expected: Runtime contract and the Planets and the sky page describe and quote the final interface and provider
result: pass
source: automated
coverage_id: 11-07-D6

### 36. [11-08] The active position provider and qualified observing service share the WGS84 height, target, frame and time policy.
expected: The active position provider and qualified observing service share the WGS84 height, target, frame and time policy.
result: pass
source: automated
coverage_id: 11-08-D1

### 37. [11-08] Both supported height modes pass comparison with the independent CSPICE position matrix.
expected: Both supported height modes pass comparison with the independent CSPICE position matrix.
result: pass
source: automated
coverage_id: 11-08-D2

### 38. [11-09] Celestial sheet RISE AND SET from the typed day: certified times in the place's zone, pending loading cells, a certified moonrise beside an indeterminate moonset, and the production adapter's Tokyo moonrise with a confirmed absent moonset
expected: Celestial sheet RISE AND SET from the typed day: certified times in the place's zone, pending loading cells, a certified moonrise beside an indeterminate moonset, and the production adapter's Tokyo moonrise with a confirmed absent moonset
result: pass
source: automated
coverage_id: 11-09-D1

### 39. [11-09] Sheet local causes and current input: unsupported Moon day beside the certified Sun, date past the qualified range, verified-height requirement, whole failed day, recoverable failure through one busy Retry, new date and new place cleared at once with late replies dropped
expected: Sheet local causes and current input: unsupported Moon day beside the certified Sun, date past the qualified range, verified-height requirement, whole failed day, recoverable failure through one busy Retry, new date and new place cleared at once with late replies dropped
result: pass
source: automated
coverage_id: 11-09-D2

### 40. [11-09] Moon card phase independence and its own cause on Home's real providers and the production engine: phase kept beside unsupported, height-limited and failed Moon days; 15 March 2027 phase supported while events are not; date past verified time data Not supported with no Retry; kernel-read failure recovered by Retry
expected: Moon card phase independence and its own cause on Home's real providers and the production engine: phase kept beside unsupported, height-limited and failed Moon days; 15 March 2027 phase supported while events are not; date past verified time data Not supported with no Retry; kernel-read failure recovered by Retry
result: pass
source: automated
coverage_id: 11-09-D3

### 41. [11-09] Shared components: AstrEventTimes, AstrMoonCard loading pulse values and loop, reduced motion, slot alignment with the data state, Loading… on the name line with one announcement, dimmed new moon at Mag 2, pill words and spoken text, Retry on the moon; mirror byte-identical
expected: Shared components: AstrEventTimes, AstrMoonCard loading pulse values and loop, reduced motion, slot alignment with the data state, Loading… on the name line with one announcement, dimmed new moon at Mag 2, pill words and spoken text, Retry on the moon; mirror byte-identical
result: pass
source: automated
coverage_id: 11-09-D4

### 42. [11-10] A valid geometric curve, a sibling event and unrelated weather survive an unsupported or indeterminate optional moonrise marker; through the production JPL adapter (London 2025-01-17) a certified rise is drawn and a failed span uncertifies it while the whole curve, the 09:46 moonset and the weather stay
expected: A valid geometric curve, a sibling event and unrelated weather survive an unsupported or indeterminate optional moonrise marker; through the production JPL adapter (London 2025-01-17) a certified rise is drawn and a failed span uncertifies it while the whole curve, the 09:46 moonset and the weather stay
result: pass
source: automated
coverage_id: 11-10-D1

### 43. [11-10] Certified rises from both local dates in order and only inside the night; a standard rise at -0.8 degrees geometric is drawn at its time on its label row without moving the curve, axes or size
expected: Certified rises from both local dates in order and only inside the night; a standard rise at -0.8 degrees geometric is drawn at its time on its label row without moving the curve, axes or size
result: pass
source: automated
coverage_id: 11-10-D2

### 44. [11-10] Every night outcome keeps the empty frame with its own pill and spoken words, Retry only for a recoverable failure (busy, single-press, quiet recovery); loading announced once; the pill joins a missing curve and a late uncertified rise
expected: Every night outcome keeps the empty frame with its own pill and spoken words, Retry only for a recoverable failure (busy, single-press, quiet recovery); loading announced once; the pill joins a missing curve and a late uncertified rise
result: pass
source: automated
coverage_id: 11-10-D3

### 45. [11-10] Task 2: supported no-night, unsupported whole night, recoverable failure and a supported night differ on one open sheet across dates with weather, zone, hourly rows, selected date and cells intact; a late night for a superseded date is dropped; 200% text in a 320-wide sheet wraps the pill and Retry under a fixed frame
expected: Task 2: supported no-night, unsupported whole night, recoverable failure and a supported night differ on one open sheet across dates with weather, zone, hourly rows, selected date and cells intact; a late night for a superseded date is dropped; 200% text in a 320-wide sheet wraps the pill and Retry under a fixed frame
result: pass
source: automated
coverage_id: 11-10-D4

### 46. [11-11] Verdict reads the qualified night and curves on the selected site; unsupported date, height required, recoverable and final failures, unsupported Moon curve, a curve missing an hour, a failed phase; the phase and other facts stay
expected: Verdict reads the qualified night and curves on the selected site; unsupported date, height required, recoverable and final failures, unsupported Moon curve, a curve missing an hour, a failed phase; the phase and other facts stay
result: pass
source: automated
coverage_id: 11-11-D1

### 47. [11-11] A new verified height is a new key; date and site race: a late night for a superseded date or place never becomes the current verdict
expected: A new verified height is a new key; date and site race: a late night for a superseded date or place never becomes the current verdict
result: pass
source: automated
coverage_id: 11-11-D2

### 48. [11-11] Highlights and Prime View on the qualified seams: site keys, unsupported night, one body outside coverage with the phase kept, height required, a short curve, unsupported Moon curve, and a new place while its curve is pending
expected: Highlights and Prime View on the qualified seams: site keys, unsupported night, one body outside coverage with the phase kept, height required, a short curve, unsupported Moon curve, and a new place while its curve is pending
result: pass
source: automated
coverage_id: 11-11-D3

### 49. [11-13] Both Phase 11 references regenerate byte-identically from verified inputs and both Dart validators reproduce the ledger numbers
expected: Both Phase 11 references regenerate byte-identically from verified inputs and both Dart validators reproduce the ledger numbers
result: pass
source: automated
coverage_id: 11-13-D1

### 50. [11-13] Public typed calls (getPositionForSite, dailyEvents, observingNightForSite, fixedDailyEvents) match the references within published limits; no Swiss
expected: Public typed calls (getPositionForSite, dailyEvents, observingNightForSite, fixedDailyEvents) match the references within published limits; no Swiss
result: pass
source: automated
coverage_id: 11-13-D2

### 51. [11-14] Typed observing night qualifies the full local-noon frame, holds a separately eligible preceding night until sunrise, and never fabricates NoNight or a night from a clipped or unresolved frame (Task 1)
expected: Typed observing night qualifies the full local-noon frame, holds a separately eligible preceding night until sunrise, and never fabricates NoNight or a night from a clipped or unresolved frame (Task 1)
result: pass
source: automated
coverage_id: 11-14-D1

### 52. [11-14] fixedDailyEvents for stored J2000 directions at -34 arcmin with typed invalid input (Task 1)
expected: fixedDailyEvents for stored J2000 directions at -34 arcmin with typed invalid input (Task 1)
result: pass
source: automated
coverage_id: 11-14-D2

### 53. [11-14] Qualified altitudeTrajectory/fixedTrajectory: exact site, interval and end sample; covered vs unsupported intervals (time scale, Earth rotation, target kernel endpoint); typed cause on failed or non-finite samples; siblings and polar NoNight retained (Task 2)
expected: Qualified altitudeTrajectory/fixedTrajectory: exact site, interval and end sample; covered vs unsupported intervals (time scale, Earth rotation, target kernel endpoint); typed cause on failed or non-finite samples; siblings and polar NoNight retained (Task 2)
result: pass
source: automated
coverage_id: 11-14-D3

### 54. [11-14] Recoverable kernel retry: one recoverable failure then one genuine same-key successful load, concurrent callers share each load, unsupported date/height never load or retry, malformed kernel not re-read (Task 2)
expected: Recoverable kernel retry: one recoverable failure then one genuine same-key successful load, concurrent callers share each load, unsupported date/height never load or retry, malformed kernel not re-read (Task 2)
result: pass
source: automated
coverage_id: 11-14-D4
## Summary

total: 54
passed: 54
issues: 0
pending: 0
skipped: 0
blocked: 0

## Gaps

[none yet]
