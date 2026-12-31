# Phase 19: changes after UAT (owner-directed, 2026-12-31)

The owner asked for the eight UAT gaps to be fixed directly, without gap plans, and then reviewed the running app and asked for
more. Commits: `0e3af25f` (app) and `8958907d` (website). This is the intended look; do not restore an older plan.

## Home
- The header date is always whole.
- The cloud cover bar and the Visibility card open Atmospherics; the Moon card opens the Moon sheet, without Trivia. All three have a pressed state.
- A Moon that does not rise shows `--:--` and no pill.
- The conditions card title is Today, Tomorrow, Yesterday or the date ("3 Jan"), in place of Tonight and Selected night.

## Atmospherics
- Seeing uses the 3-hour temperature change, ground wind and the 250 hPa wind. The wind limits (60, 100, 140, 180 km/h) are an estimate, not checked against observations.
- Above 70% cloud, seeing reads `--`.
- The hourly table has a Jet Stream column: green to 100 km/h, amber to 180, red above.

## Forecast day rows
- "Today, 31 Dec" at type step 0, the cloud value under it at step -1, the sky state on the title's line with five bars under it.
- No cause line on the row; the cause stays on Home.
- Bars: Milky Way visible 5, Starry skies 4, Planets visible 3, Few stars 2, Cloudy 1, Too much light 0.

## Events (Home and Forecast, one component)
- The section is one card with a large centred heading. Upcoming events has a card per date, the full date as its subheader.
- No map button on an event row. The visibility tag stands in its place, the window under the name. This reverses the map control of OPEN-4b for these two sections; the component still supports it.

## Object graph
- The blue Moon area is altitude times the lit fraction, so it matches the Moon's own curve only near a full Moon. Documented, not changed.

## Open
- `website/scripts/check-docs.mjs` still asserts the replaced date-column form of the event list (`_besideWidth` and the 300px container query), so `npm run check` fails on that one line. Changing the check needs the owner's permission.
