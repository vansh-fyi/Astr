---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "33"
subsystem: website-component-and-science-pages
tags: [website, mdx, documentation, sky-states, weather-clouds, event-row, event-list]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: Events of today (19-16), map control (19-18), night-keyed Forecast rows (19-19), Upcoming events (19-23), acceptance plans 19-24 to 19-28, meteor shower gate (19-35)
provides:
  - "Nine website pages whose sentences, what-the-app-uses-today cells and excerpts match the code as it now stands"
  - "A stated, honest account of the +10 night (F1), meteor showers not offered (D-03), and the legacy Darkness and Prime View calculators still in use"
affects: [19-29]

commits: 1
plan_head_before: 35106e56cfd535ecc99f438b9c3a7f8169d0555f
plan_head_after: be18a22e50f2c3b66e4592b2cc9c5f79f6285e2c

actuals:
  tokens: 5000   # chars/4 over the realized diff (9 pages, 56 insertions and 52 deletions)
  tasks: 1
  commits: 1

key-files:
  created: []
  modified:
    - website/content/components/event-row.mdx
    - website/content/components/event-list.mdx
    - website/content/components/forecast-day-row.mdx
    - website/content/components/list-row.mdx
    - website/content/components/icon-tile.mdx
    - website/content/components/toast.mdx
    - website/content/components/night-calendar.mdx
    - website/content/sky-states.mdx
    - website/content/weather-clouds.mdx

key-decisions:
  - "Pages state what the code does: the visibility slot is drawn only by the Event row, no screen draws the disclosure row, and the legacy Darkness and Prime View calculators are still live."
  - "The check requires the word Proposal on event-list.mdx for the date column, so the page keeps it and adds that the owner answered OPEN 10 as the default."

requirements-completed: []  # UX-01, UX-02 and UX-03 stay open: this plan reconciles website pages only; plan 19-29 and phase verification remain

completed: 2026-12-28
---

# Phase 19 Plan 33: Website component and science page reconciliation Summary

**Nine website pages now describe the finished phase as the code has it, including the facts that do not flatter it: the +10 night shows only an astronomical state with Weather unavailable, no meteor shower is offered, and the old Darkness and Prime View calculators still run.**

## What was done

Each page was read against the code (the screens, providers and design-system files named below), not against the earlier plans' summaries alone.

- **event-row.mdx.** Every Home-only cell now also names Forecast, Upcoming events. The map button cell names which events open which body (Moon phases and lunar eclipses the Moon; equinoxes, solstices and solar eclipses the Sun; oppositions and elongations their planet; a conjunction its first-named body) and the Sky Map's live-time limitation (OQ-8). Window words now say they count local days from the selected night (` tomorrow`, ` in 3 days`), the words the Objects projection builds. A new paragraph says meteor showers are not offered (D-03 not cleared) and lists the registered finders.
- **event-list.mdx.** Day-offset words and the map button on Moon phase and equinox or solstice rows are stated; the registered finders and the absence of meteor showers are stated; the date column keeps the word Proposal (the check requires it) with the note that the owner answered OPEN 10 as the default.
- **forecast-day-row.mdx.** The +10 night is named as the one night in the beyond-coverage state today (F1); the star rating carries its removal note.
- **list-row.mdx.** The visibility slot is now stated as drawn only by the Event row (Home and Forecast); the Objects rows show their verdict as the trailing pill. The disclosure row is stated as built but not drawn by any screen: the ISS pass rows and the Preview on Sky Map the page described are not in the app (the satellite page shows Position now and orbit details, no pass list). Selected-row and size cells name the screens.
- **icon-tile.mdx.** The note and the sizes cell list the screens and components that really draw the tile; Highlights is no longer listed as a user; large (89) tiles are stated as drawn by no screen today.
- **toast.mdx.** The what-the-app-uses cell lists the screens that call the toast, including the Forecast and Home event map button message.
- **night-calendar.mdx.** Names its two users, the top bar's date button and the Sky Map's night control, both through the night picker sheet.
- **sky-states.mdx.** The state word is Starry skies, as the app writes it. The horizon bullet now says the last night rated from its own weather is +9 and the +10 night, only partly inside the retained window, shows its astronomical state with the pill Weather unavailable (F1, open for the owner). The What this replaces table no longer says DarknessCalculator, PrimeViewCalculator, QualityCalculator and StargazingLogic were removed: the first two still draw the DARKNESS readout and the Prime View, and the last two are unused but still in the repository. The limits bullet about the DARKNESS readout no longer says it changes in Phase 19.
- **weather-clouds.mdx.** The variable table uses the names the code requests (`cloud_cover`, `relative_humidity_2m`, `wind_speed_10m`, `weather_code`); How it is used today names the hour the cards read and says the Prime View is still the older calculation; Upcoming events and its Clouds not included note are described; the legacy Darkness and Prime View limit no longer promises a later phase; the star rating carries its removal note.
- **highlights.mdx and manifest.json were checked and needed no change.** Highlights already says the component is retained and unused by a screen. The manifest lists 145 files and the sync check reports none missing.

## Verification (real results)

All run from `website/`, in the plan's order, twice: once after the page edits, and again after the last edit (the Proposal word on event-list.mdx), so the final commit's content is what passed.

- `node scripts/sync-source.mjs --check`: ok, 145 source copies match, 0 originals missing.
- `npx tsc --noEmit`: exit 0.
- `npm run lint`: exit 0.
- `npm run build`: exit 0. `npm run build:turbo`: exit 0.
- `npm run check`: exit 0 (39 ok lines, no FAIL). It first failed once, on event-list.mdx lacking "Proposal"; I restored that word (an honest edit) rather than touch the check.
- `npm run check -- --http prod`: exit 0 (pages 200 with expected content, headless console clean, server log clean).
- `rg -n "star rating|ForecastLogic|HighlightsFeed|Tonight's highlights|QualitativeConditionService" website/content`: five hits, all dated history sentences that carry the Phase 19 removal note (weather-clouds.mdx, forecast-day-row.mdx, three in sky-states.mdx).

**Not run:** no Flutter analyze or tests (no app file changed), no screenshot of the pages at desktop or narrow width (the plan changed text and table cells only, not layout), no physical-device run. No production service was called.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Pages described behaviour the code does not have**
- **Found during:** Task 1
- **Issue:** list-row.mdx said the Objects rows take the visibility slot and that the ISS pass rows draw the disclosure row; neither is true. sky-states.mdx said four legacy calculators were removed when two are live and two are unused but present. weather-clouds.mdx listed old Open-Meteo variable names.
- **Fix:** each sentence now says what the code does.
- **Files modified:** list-row.mdx, sky-states.mdx, weather-clouds.mdx
- **Commit:** be18a22e

**Total deviations:** 1 auto-fixed (Rule 1). **Impact:** content is truer; no code, token or check changed.

## Notes for later plans and the owner

- **Plan 19-29 (repository documents).** `docs/runtime-contracts.md` (the Atmospherics DARKNESS bullet) and `docs/astr_sky_synthesis.md` still say the DARKNESS readout gets the natural term "until Phase 19". Phase 19 did not change it, so those sentences are now stale. I did not touch them (outside this plan's files).
- **Owner decision still needed.** F1 (the +10 night is only partly inside the retained weather window) is now stated on the pages as a gap, not a design. The two fixes (end the window one day later, or rate the covered hours only) are contract changes.
- **Owner decision still needed.** The ISS pass list and the disclosure row exist as a documented component only. If the owner wants the pass list back, that is new app work; if not, the component page's ISS examples could be retired.
- Files outside the plan's list: none. `manifest.json` and `highlights.mdx` were in the list and needed no edit.

## Self-Check: PASSED

- All nine modified pages exist and are in commit be18a22e (verified with `git show --stat`).
- Commit be18a22e is an ancestor of HEAD.
- The website verification order exits 0 on the final content.
