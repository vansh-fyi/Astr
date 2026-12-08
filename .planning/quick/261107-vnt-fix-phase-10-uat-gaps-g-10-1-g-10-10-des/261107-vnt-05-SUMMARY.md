---
phase: quick-261107-vnt
plan: "05"
subsystem: home-layout
status: complete
gap_ids: [G-10-10, G-10-6, G-10-5]
requirements: [UX-02, RUN-02, DOC-01]
tags: [cloud-bar, hero-region, home-spacing, offline-verdict, docs-parity]
provides:
  - "AstrCloudBar keeps the label at the leading edge and the error group (message and Retry, or the message alone) at the trailing edge in the fit, wrapped and 200 percent cases, as the React bar does"
  - "AstrHeroRegion (and React AppHeroRegion): minimum height AstrLayout.major of the scrolling viewport, content centred"
  - "Home: hero in the region, then f55 to the first card, f21 between cards, f34 before the highlights"
  - "cloud-bar.mdx trailing-edge contract with a narrow live example; sky-hero.mdx Hero region section with a live frame example and the rows in the tokens table"
key-files:
  modified:
    - website/content/components/cloud-bar.mdx
    - website/content/components/sky-hero.mdx
    - website/src/components/app/app-widgets.tsx (own hunks only)
    - website/src/components/app/app-ui.css (own hunks only)
    - website/src/components/app/playground.tsx (own hunks only)
    - website/src/mdx-components.tsx (own hunks only)
    - website/content/flutter/astr_widgets.dart
    - lib/core/design/astr_widgets.dart (cp mirror, cmp equal)
    - lib/features/dashboard/presentation/home_screen.dart
    - website/content/source/lib/features/dashboard/presentation/home_screen.dart (synced copy)
    - test/core/design/astr_widgets_test.dart
    - test/features/dashboard/presentation/pages/home_screen_test.dart
decisions:
  - "Hero region share AstrLayout.major (0.618) of the measured scroll viewport, and the gaps f55 / f21 / f34, are PROPOSALS FOR OWNER REVIEW: derived from layout.mdx (golden section) and spacing.mdx rules 2 and 3; the pages give the rules, not a Home arrangement. Stated as such on sky-hero.mdx."
  - "The Flutter cloud bar head is a small custom RenderBox (_AstrCloudHead): a Wrap cannot right-align a lone wrapped child, and a flex Row cannot wrap. Label beside the group with an f13 gap when it fits, else the group on its own line f5 below, right-aligned."
  - "Docs-only React helpers AppFrame (fixed width f233 / height f610 frame) and AppCloudBarNarrow (client component, because Retry needs a callback that MDX cannot pass from a server page) were added and registered in mdx-components."
actuals:
  tokens: 110000
  tasks: 3
  commits: 5
plan_head_before: 69f597d0176fa906690b9b9fba0925417f672ff8
plan_head_after: 08e25190957ca49c80218258ce208823f14dcd50
---

# Phase quick-261107-vnt Plan 05: Cloud bar trailing edge, Home hero region, offline verdict Summary

**The Flutter cloud bar now keeps its Weather unavailable group at the trailing edge in every case, Home gives the hero the golden major share of the scroll viewport with the documented gaps, and the offline verdict is proved visible with a wide Retry.**

## G-10-5 did NOT reproduce

With the internet off (weather forecast `failed(offline)`, zone usable, real `skyVerdictResultProvider`, 390 by 844, top inset of status bar plus top bar), a probe of the OLD Home layout (before the region) found `No verdict`, `Weather unavailable for this time` and a Retry at least f89 wide, all inside the viewport and below the top bar, and Retry asked the weather owner once and disabled while busy. So the hidden verdict area could not be reproduced at widget level, and no cause was found or fixed in `home_sky_hero.dart`. The visibility assertions are kept unweakened as acceptance tests (they now run against the region layout). The original report may come from something a widget test with overridden providers does not cover: the real provider chain and timing on a device (for example the verdict staying on Reading the sky while a backed-off or timing-out network read settles), the sky background behind the hero, or the owner's device state. A real offline run on a device was NOT run.

## What was done

1. **Site first (23d45af).** `cloud-bar.mdx`: trailing-edge contract (fit, wrapped, 200 percent, no callback), a narrow live example (inside `--container-f233`), Usage and tokens row. `sky-hero.mdx`: Hero region section (share `--phi-inverse` / `AstrLayout.major` from layout.mdx; f55, f21, f34 from spacing.mdx rules 2 and 3, each with CSS and Dart token), live frame example (`--container-f610`), rows in the tokens table. React: `AppHeroRegion`, `AppFrame`, `AppCloudBarNarrow`, `.app-hero-region` and `.app-frame` rules (tokens only), playground toggles Narrow column and In Home's hero region with matching React and Flutter code strings. The visibility card sample note is now Offline instead of the stale not-covered note (React doc comment, playground, Dart doc comment).
2. **Component (5ba7026 website, 0bb94e3 app).** Tests first (RED: 4 of the trailing cases at 390 failed, region class missing). `_AstrCloudHead` render object replaces the head `Wrap`; `AstrHeroRegion` added; canonical file copied to the mirror with `cp` and confirmed with `cmp`. mdx excerpt symbols updated.
3. **Home (2104118 app, 08e2519 website).** `LayoutBuilder` measures the scroll viewport; hero in `AstrHeroRegion`; gaps f55, f21, f34. Tests for the region share and centring, the three gaps, Reading the sky inside the region, and the offline verdict. Synced `home_screen.dart` source copy committed separately.

## Verification (printed results)

| Check | Result |
|---|---|
| `flutter test test/core/design` | 186 passed, 0 failed |
| `flutter test test/features/dashboard test/core/design/token_guard_test.dart test/core/design/token_mirror_test.dart` | 303 passed, 0 failed |
| `flutter analyze` on touched libs and tests | no errors or warnings; infos only (directive ordering in the Home test, which was already unsorted, and the like) |
| `cmp website/content/flutter/astr_widgets.dart lib/core/design/astr_widgets.dart` | identical |
| tsc, eslint, CSS brace balance (315 / 315) | pass |
| Website gate script | `RESULT: all website gates passed.` (tsc, lint, sync, sync --check 88 copies, build, build:turbo, check, check --http prod: console and server log clean) |
| Visual review | Headless Chrome screenshots of `/components/cloud-bar` (1280 wide) and `/components/sky-hero` (1280 wide) from a local `next start` that I started and stopped: narrow bar shows the group on its own line with Retry at the right edge; hero frame shows the hero centred in the upper region and the card below. NOT done: a narrow (about 500 wide) screenshot, and any look at the Flutter app on a device. |

## Deviations from Plan

**1. [Rule 3 - structure] Custom render object for the cloud bar head.** The plan said to replace the head layout; no stock widget gives fit-beside plus wrapped-right-aligned, so `_AstrCloudHead` was written (about 90 lines, documented, with intrinsics and dry layout).

**2. [Rule 2 - docs needed to stay 1:1] `AppFrame` and `AppCloudBarNarrow`** registered in `mdx-components.tsx`; needed because a server MDX page cannot pass an `onRetry` function and the examples need a fixed frame.

**3. [Test note] Ahem font.** The test font is wide (13 px per glyph), so at 390 the group wraps in tests; the fit case is tested at 610 and the wrapped cases at 390, 233 and 200 percent. With the real font the group may fit beside the label at 390; both paths are covered.

`home_sky_hero_test.dart` and `home_sky_hero.dart` were listed in the plan but needed no change (the hero itself is unchanged; the offline acceptance test is in `home_screen_test.dart`).

## Not verified (stated plainly)

- No real offline run on a device or simulator; no look at the Flutter UI on a screen. Layout is proven by widget tests with fakes at 390 by 844.
- The offline report (G-10-5) was not reproduced and has no found cause (see above).
- Narrow-width (about 500) browser screenshot of the two pages not taken.
- No Cloudflare deploy and no production call.

## Notes for owner review

- Proposals: hero region = 0.618 of the scroll viewport; gaps f55 (section), f21 (cards), f34 (before highlights). The card pair keeps its internal f13 gap (not touched).
- The region measures the scroll viewport (below the status bar and top bar), not the whole screen.

## Known Stubs

None.

## Threat Flags

None new. T-vnt-12: offline path pinned by test (No verdict, factual line, Retry; no verdict shown). T-vnt-13: owner hunks in `app-widgets.tsx`, `app-ui.css`, `playground.tsx` and `mdx-components.tsx` were left in the working tree; only my hunks were staged through a merge-built blob, mirror verified with `cmp`.

## Commits (plan base 69f597d)

- 23d45af docs: cloud bar trailing edge, hero region and Home spacing rows with React examples
- 5ba7026 feat: canonical `AstrCloudBar` trailing group and `AstrHeroRegion` (website)
- 0bb94e3 feat: mirror and tests (app)
- 2104118 feat: Home hero region, gaps, offline verdict tests (app)
- 08e2519 docs: synced `home_screen.dart` source copy (website)

## Left unstaged / uncommitted (owner hunks, untouched)

`.gitignore`, `android/gradle/wrapper/gradle-wrapper.properties`, `docs/catalogue-spec.md`, `docs/next-steps.md`, the remaining hunks of `website/src/components/app/app-widgets.tsx`, `app-ui.css`, `playground.tsx`, `website/src/mdx-components.tsx` (and `app-feedback.tsx`, `app-foundations.tsx`, `app-graphs.tsx`, `app-icons.tsx`, `app-object-graph.tsx`, `graph-pill.tsx`, `tokens.ts`, `styles.css`, `docs-nav.ts`, `check-docs.mjs`), `website/content/source/manifest.json`, the owner's other component pages and new untracked pages and route folders, the deleted `website/content/source/lib/...` copies, untracked `night_picker_sheet.dart` copy, `android/build/`, and `.planning` files.

## Self-Check: PASSED

- 23d45af, 5ba7026, 0bb94e3, 2104118, 08e2519 are ancestors of HEAD; `git rev-list --count 69f597d..HEAD` = 5.
- Canonical and mirror `astr_widgets.dart` are byte-identical.
