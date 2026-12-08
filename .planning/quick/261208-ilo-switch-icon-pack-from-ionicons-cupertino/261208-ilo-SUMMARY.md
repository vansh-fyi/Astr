---
phase: quick-261208-ilo
plan: "01"
subsystem: design-system, icons
tags: [icons, tabler, website, flutter, tabler_icons_plus]
status: complete
requirements: [ILO-01, ILO-02, ILO-03, ILO-04, ILO-05]
key-files:
  created:
    - website/public/licenses/tabler-icons.txt
  modified:
    - website/src/components/app/app-icons.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/docs/docs-mobile.css
    - website/content/flutter/astr_widgets.dart
    - lib/core/design/astr_widgets.dart
    - pubspec.yaml
    - NOTICE
  deleted:
    - website/public/licenses/cupertino-icons.txt
decisions:
  - "Tabler Icons 3.56.0 outline everywhere, stroke only; active state is colour and glow, never a filled glyph (owner decision, 8 December 2026)"
  - "tabler_icons_plus pinned exactly at 3.56.0; cupertino_icons removed because nothing used CupertinoIcons any more"
  - "Filled/outline pairs collapse to one constant (pin/unpin in location_options_sheet, constellations tile in sky_map_screen)"
commits: 3
plan_head_before: 66f76bd2189aa38bdf13c78498efc1d6cd058de9
plan_head_after: cea52eccd2e777d65b5684c38fef9041befb5508
actuals:
  tasks: 3
  commits: 3
completed: 2026-12-08
---

# Quick 261208-ilo: Switch icon pack from Ionicons and Cupertino to Tabler

One icon pack, stroke only: the web Glyph renderer now draws Tabler Icons 3.56.0 outline paths as strokes, and the Flutter app uses `TablerIcons` from `tabler_icons_plus` 3.56.0 at every call site, including the sky map.

## Commits

| Commit | Hash | Scope |
| --- | --- | --- |
| A | 63184c5 | Website: Glyph renderer, stylesheets, docs chrome icons, pages, playground generators, `astr_widgets.dart` source, licence file |
| B | 664edea | App: `pubspec.yaml`, `NOTICE`, 17 call-site files, mirrored `astr_widgets.dart`, 2 tests |
| C | cea52ec | Synced copies under `website/content/source` |

No fourth commit: the screenshots showed no defect. Docs artifacts (SUMMARY, STATE, PLAN) are not committed here.

## What changed

- `app-icons.tsx`: `GlyphName` gained `menu`, `copy`, `check`. `GLYPHS` is now arrays of Tabler path strings, copied verbatim from the pinned jsDelivr release (extraction script asserted every element was a `path`). `Glyph` renders `className="app-glyph"`, stroke 2, round caps and joins, and gives each path its own `fill="none"`, so no stylesheet fill on the svg can fill a glyph.
- `app-ui.css`, `docs-mobile.css`: fill declarations removed from glyph-only rules (info pill, cloud bar message, tile, row mark); field leading glyph and docs search glyph now colour the stroke. Button rules keep their svg fill for the brand logos that share them, with parallel `.app-glyph` stroke rules (glass button takes the tone, selected or pressed glass takes the ink). Braces balanced.
- Docs chrome: Copy button and mobile menu icon now use `Glyph` (`copy`, `check`, `menu`, `close`).
- Pages and playgrounds: every `Ionicons`, `CupertinoIcons` and Material `Icons.*` name under `website/` (outside `content/source`) is now a `TablerIcons` name. The icon rule is stated once on the Icon tile page (DocNote plus a "Glyph set" row in Design tokens), marked as the owner's decision of 8 December 2026.
- `astr_widgets.dart`: site source changed first, then copied to `lib/core/design/` (`cmp` identical). Imports `tabler_icons_plus`; info glyph is `TablerIcons.infoCircle`, Retry is `TablerIcons.rotate`; doc comments reworded.
- App: 17 `lib/` call-site files converted by a one-off script with per-file replacement counts asserted; `cupertino.dart` show-imports removed where only the old glyph used them (`visibility_graph_widget.dart` keeps its full cupertino import because it supplies widgets, not icons). Two tests updated (`astr_widgets_test.dart` also lost its now-unnecessary cupertino import).
- `NOTICE`: Cupertino section replaced by a Tabler Icons section with the MIT text from the package LICENSE (both copyright lines).

## Verification results

### Website (from `website/`)

| Gate | Result |
| --- | --- |
| `npx tsc --noEmit` | run, pass |
| `npm run lint` | run, pass |
| `npm run build` (webpack) | run, pass |
| `npm run build:turbo` | run, pass |
| `npm run check` | run, pass (97 source copies match) |
| `npm run check -- --http prod` | run, pass (pages 200, Chrome console clean, server log clean) |
| brace balance, old-pack grep, Material grep, `app-glyph` in built pages | run, pass |

### App

| Gate | Result |
| --- | --- |
| pre-adoption check of `tabler_icons_plus-3.56.0` archive | run: no android/ios/macos/linux/windows folders, no native library files, MIT licence (Deveji and Paweł Kuna), all 36 mapped `TablerIcons` names present. Publisher (deveji.com) was taken from the plan, not re-queried. |
| `flutter analyze` on changed directories | run: 0 errors. 314 issues, all `info` or pre-existing (one pre-existing `unused_import` warning in untouched `user_locations_provider.dart`). The one issue my change caused (unnecessary cupertino import in `astr_widgets_test.dart`) was fixed. |
| targeted tests (`test/core/design`, `test/app`, trivia card test) | run, pass (390). The trivia finder needed no narrowing. |
| full `flutter test` | run, pass: 1966 passed, 12 skipped, 0 failed |
| `cmp` of the two `astr_widgets.dart` files | run, identical |
| `node website/scripts/sync-source.mjs --check` | run, pass |
| `flutter build ios --release --no-codesign` | run, pass (Runner.app 82.6 MB) |

### Font sizes in the built iOS release

- `tabler-icons.ttf` (outline): 9,188 bytes, down from 1,987,460 (tree-shaken, well under the 100,000 limit)
- `tabler-icons-filled.ttf`: 300,436 bytes, ships whole because nothing references it (known cost, accepted in T-ilo-03)
- No `cupertino_icons` font in the release output.
- Web (dart2js) builds do not subset the outline font meaningfully (about 1.8 MB left per the plan's earlier measurement). That was not rebuilt here; it is reported as a known limit only.

### Screenshots (headless Chrome, `next start` on 127.0.0.1:3109, stopped afterwards)

Captured at 1440 and 520 wide in `.planning/quick/261208-ilo-switch-icon-pack-from-ionicons-cupertino/shots/` for icon-tile, button, text-field, nav-bar, pill, status and cloud-bar, and each was reviewed. Strokes are visible at the small and medium tile sizes, the tile glow still reads, the active nav tile glyph takes the ink on the tone fill, the text field leading glyph is muted, the info pill and cloud bar message glyphs match the text, the search glyph and the Copy button glyph draw, the mobile menu tile shows at 520, and no glyph is a filled blob or clipped. The Selected and Disabled tile states and the glass-selected button were not toggled in the headless browser, so those two colour rules were verified by reading the CSS and the nav tile, not by a dedicated screenshot.

## Deviations from Plan

None that changed scope. Notes:
- `visibility_graph_widget.dart` keeps `import 'package:flutter/cupertino.dart'` (removing it broke widget names), so the plan's "remove if nothing else uses it" resolved to "keep".
- `cupertino_icons` was removed from `pubspec.yaml` (nothing referenced `CupertinoIcons` in `lib` or `test`); the release build gave no missing-font warning.

## Pending for the owner (not done here)

- The Flutter screens were covered by the analyzer, widget tests and a release build only. The shell, the sheets and the Sky Map screen have not been looked at on a simulator or device. Please check them, including the location options pin row, the constellations tile and the sky search icons.
- Open the screenshots in the `shots/` folder to confirm the look.

## Open items

- Root `CLAUDE.md` line 100 still lists `ionicons ^0.2.2`. It is the owner's file and was not touched.
- `docs/phase-10-reconciliation.md` still describes the old glyph as history.
- `pubspec.lock` is git-ignored, so the exact `tabler_icons_plus` pin lives only in `pubspec.yaml`.
- Unrelated dirty paths (`.gitignore`, `docs/*`, `android/gradle/wrapper/gradle-wrapper.properties`, untracked `android/build/`, `.planning/*`) were present or not mine and were left unstaged.

## Self-Check: PASSED

Commits 63184c5, 664edea and cea52ec exist on `feat/reliability-foundation`; `website/public/licenses/tabler-icons.txt`, the SUMMARY and the screenshot files exist; the mirror `cmp` is clean.
