---
phase: 18-extensive-catalogue-discovery-and-observing-details
kind: post-uat-change-record
date: 2026-12-27
status: implemented; ready for /gsd-verify-work 18
authority: owner-directed, made by hand against the running app on the iPhone 17 Pro simulator
---

# Phase 18: changes made after the UAT began

**Read this before verifying, reviewing, planning or touching anything in Phase 18.** The owner started `/gsd-verify-work 18`, found the Objects UI unacceptable, stopped the UAT and fixed the UI and several behaviours directly. Everything below is **intended**. Where `18-VERIFICATION.md`, `18-REVIEW.md`, `18-SUMMARY.md` files, the UAT file or the matrix in `docs/catalogue-spec.md` describe the older behaviour, this record and the amended `18-UI-SPEC.md` ("Post-UAT amendments") win. **Do not revert any of it to match an older plan.**

## Why this file exists

The previous UI work followed the plans literally and produced screens the owner called unusable: a status line, a scope line and a pill under every group, a "Mag" pill on every row, the same sentence repeated on every row, Recents and Popular lists that looked different from the category lists. The owner fixed it by direction, one change at a time. The lesson recorded for agents is in `18-UI-SPEC.md` ("Guardrails for any agent touching this UI"): do exactly what is asked, use the design system, look at it running, never invent copy, never restyle what the owner chose.

## What changed

### Objects screen
- Title **Celestial Objects** / **Explore the cosmos**; category tabs (Planets, Satellites, Stars, Constellations, Galaxies, Nebulae, Clusters) under the field, **hidden while the field is focused or holds text**.
- Empty field: the category list. Focused empty field: **Recents (no heading), newest first**; the Clear tile shows while focused and, on an empty field, ends the focus. A press outside the field ends the focus.
- One row card for every catalogue object (picture, name, rise and set, **verdict pill at the end**: Excellent / Good / Fair / Poor / Very poor / Not visible / Too cloudy / Ended, tinted `aurora-green` / `deep-space` / `sodium-airglow` / `oxygen-airglow` / `oxygen-airglow` / `space-grey` x3). No Mag pill. No UTC offset. "Brightness can't be compared" is never drawn on a row. Search results show the **family glyph**; Recents and the category list show the **picture** (placeholder per family: `catalogueFamilyPlaceholder`).
- Search backdrop: a gradient from the page ground through `deepSpace` 900 and 800 (documented exception in the component ledger).
- Search states reduced to a spinner, the rows, `No results found`, and one short line when nothing could be asked.
- Typing was reproduced as a simulator keyboard problem (letters stopped after the first on every field, including unrelated ones); the app's field was verified in tests to keep focus.

### Object-detail page
- Identity centred, no Source cell, no Family card on a satellite, **Comet / Asteroid / Interstellar object** wording, full compass names, a plain-words line under Altitude, card labels one step up and muted, Altitude and Azimuth centred, `Brightness` (not Magnitude) with the design system's info button and a toast when unknown, the verdict pill in its head when known, centred prominent headings (Position, Position now), "Observing guidance" heading removed, no UTC pill under Rises and Sets.
- **Show on Sky Map** button below the Family and Brightness cards, only for what the Map holds (`skyMapHolds`) or a satellite with a NORAD number. The Map accepts `/sky-map?find=<name>`.
- **One shared satellite page** (the ISS absorbed): identity, Sky Map button, Position now, then passes and orbit details where there is data.
- **Satellite page, reworked by the owner after the shared page (final, "looks perfect"):** the satellite's own orbit (cached Sky Map group first, else one request for that NORAD number, refreshed on the GP cadence while the page is open) drives live Position readouts, a **ground-track card** (`satellite_day_section.dart`: "Passing over the <ocean>" from bundled Natural Earth marine outlines, else "Above lat, lon"), and the same Visibility graph as other objects; no orbit-status message is shown and a missing position uses the readout placeholders. On the Sky Map a satellite preview is now **the same noon-to-noon, five-minute path panel as every other object, night arrows included** (owner-directed, 2026-12-27; it was a 30-minute window in 5-second steps with no arrows); positions are approximate and clipped to two days from the orbit epoch (was one). The layer re-places its markers when a preview's sample is the frame it last answered. The app warms the CelesTrak active-group cache once after the startup intro. `AstrLegend` labels wrap (`Flexible`). New asset `assets/data/natural_earth_oceans.json` (public domain, provenance in `natural_earth_oceans.md`). Helper `satellitePositionSite` gives Objects and Sky Map the same observer height.
- **Sky Map preview panel (owner-directed, 2026-12-27):** a selected object **follows the live clock** (no more pause and "Showing Past") until the person moves the slider; the marker is blended to the live moment. Panel layout: reload tile top left (space grey; back to live, preview stays open), title and "27 Dec · 23:50 · 19° NNE" (date without weekday, `IssLocalTime.date`), close tile top right (space grey; closes the preview), the graph, then the Previous/Next night arrows either side of the date axis. **Aim phone, Center and Now are removed** (phone-aim from this panel is gone by decision). Satellites use this same panel (see above). "Distance from you" on the satellite page spans the full width.
- A comet or asteroid found by search computes its position (JPL orbit by designation, then the device model, then JPL Horizons).

### Behaviour and data
- Name search is automatic and in the background (all families); no `Search online` rows. All eight search operations cleared; ninth operation `jpl_horizons_ephemeris` added. JPL's bare "not found" reply is read as a confirmed empty answer. The registry reads its contact string at request time and is built once (rebuilding it rebuilt every orbit client).
- Seed grown from 32 to 138 objects; 106 permanent IDs appended to the ledger with a new `--append-growth` mode (original 49 lines byte-identical, decision record untouched, ledger 207 lines, `--check` passes); `legacy_id_table_data.dart` regenerated. Satellites list: Moon, ISS, Hubble, Tiangong, Chandra, Aqua.
- Location sheet: one action, **Select Location** (the last-known button and caption were removed).

### Design system
Optional parameters added to existing components, defaults unchanged: `AstrReadout` (`largeLabel`, `centered`, `badgeTone`), `AstrPill` (tone `spaceGrey`), `AstrSectionHeader` (`prominent`), `AstrGlassTextField` (`onFocusChanged`, `unfocusOnTapOutside`, `clearWhenFocused`), `AstrGuidanceCard` (`showWords`). Mirrored byte for byte into `website/content/flutter/`; `website/content/source` synced (`npm run sync`); `npm run check` passes. **Owed:** the website component pages and React versions for these options (website-first rule was not followed; see `261012-p4h-NEW-COMPONENTS.md`), and the decision on the backdrop gradient.

## Verification state at hand-over

- `flutter test` (whole repo): see the final line of the hand-over message; the Objects, detail, ISS route, location sheet and navigation tests were rewritten to the behaviour above, tests of removed UI (status pills, Retry, scope line, `Search online` rows) were deleted.
- `cd website && npm run check`: passes.
- `python3 scripts/catalogue_id_ledger.py --check` and `--check-dart`: pass.
- Seen on the simulator by the owner: Objects (lists, Recents, search, spinner, gradient), comet detail, ISS and satellite pages, location sheet. **Not seen on a device, with TalkBack or VoiceOver, at 200% text on the new screens, or in Red Mode.** The original UAT items 2 and 3 are therefore still open and are updated in `18-UAT.md`.
- Live service behaviour was checked by hand for JPL SBDB, JPL Horizons and CelesTrak SATCAT (one request each, project contact string). Sesame did not answer directly (redirect). No live capture matrix was re-run.

## Known open items
1. Website pages and React versions for the new component options; decide the search backdrop gradient (document it or use `AstrGradients.extinction`).
2. Sesame is redirected by CDS Strasbourg to a mirror; decide whether to point the operation at the mirror host.
3. The ISS passes and orbit-details sections were moved and restyled, not redesigned; the owner may still want them reworked.
4. Search results truncate silently at 50 rows (the truncation notice was removed on purpose).
5. A comet whose JPL orbit epoch is far from today is placed by Horizons (one extra request per page open, not cached across restarts).
6. `docs/next-steps.md` and the matrix rows in `docs/catalogue-spec.md` section 12 still describe provider operations as gated; the clearance is now given.
