---
phase: quick-261208-ilo
plan: "01"
type: execute
wave: 1
depends_on: []
files_modified:
  - website/src/components/app/app-icons.tsx
  - website/src/components/app/app-ui.css
  - website/src/components/docs/docs-mobile.css
  - website/src/components/docs/code-block.tsx
  - website/src/components/docs/docs-shell.tsx
  - website/src/components/app/playground.tsx
  - website/src/components/app/component-playgrounds.tsx
  - website/content/components/nav-bar.mdx
  - website/content/components/highlights.mdx
  - website/content/components/cloud-bar.mdx
  - website/content/components/moon-card.mdx
  - website/content/components/conditions-card.mdx
  - website/content/components/pill.mdx
  - website/content/components/status.mdx
  - website/content/components/icon-tile.mdx
  - website/content/components/button.mdx
  - website/content/components/text-field.mdx
  - website/content/flutter/astr_widgets.dart
  - website/public/licenses/tabler-icons.txt
  - website/public/licenses/cupertino-icons.txt
  - website/content/source/lib/**
  - pubspec.yaml
  - NOTICE
  - lib/core/design/astr_widgets.dart
  - lib/app/router/night_picker_sheet.dart
  - lib/app/router/scaffold_with_nav_bar.dart
  - lib/features/catalog/presentation/screens/object_detail_screen.dart
  - lib/features/catalog/presentation/widgets/celestial_trivia_card.dart
  - lib/features/catalog/presentation/widgets/object_list_item.dart
  - lib/features/catalog/presentation/widgets/visibility_graph_widget.dart
  - lib/features/context/presentation/widgets/location_sheet.dart
  - lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
  - lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart
  - lib/features/dashboard/presentation/widgets/highlights_feed.dart
  - lib/features/profile/presentation/profile_screen.dart
  - lib/features/profile/presentation/screens/add_location_screen.dart
  - lib/features/profile/presentation/screens/locations_screen.dart
  - lib/features/profile/presentation/widgets/location_options_sheet.dart
  - lib/features/sky_map/sky_map_screen.dart
  - lib/features/sky_map/sky_object_sheet.dart
  - lib/features/sky_map/sky_search.dart
  - test/core/design/astr_widgets_test.dart
  - test/features/catalog/presentation/widgets/celestial_trivia_card_test.dart
autonomous: true
requirements: [ILO-01, ILO-02, ILO-03, ILO-04, ILO-05]

estimate:
  tokens: 110000
  raw_tokens: 110000
  tasks: 3
  confidence: low

must_haves:
  truths:
    - "Every web glyph is a Tabler Icons 3.56.0 outline icon: path data copied verbatim from the pinned release, drawn as strokes on a 24 grid (stroke 2, round caps and joins) with no fill. Glyph gives every path its own fill none, so no svg-level fill rule in any stylesheet can fill a glyph."
    - "Colour roles are unchanged on the web: a tile glyph takes currentColor with its glow, a glass button glyph takes the tone, a selected or pressed glass control takes the ink, a field's leading glyph takes the muted colour, the info pill and cloud bar message glyphs take the text colour. Active, selected and pressed states change colour and glow only; no filled variant exists anywhere (owner decision)."
    - "Nothing under website/ outside content/source names the old packs or a Material Icons constant: pages, playground generators and the design-system source show TablerIcons names, and each Flutter snippet names the Tabler icon that matches the glyph the same page draws on the web."
    - "The app depends on tabler_icons_plus pinned at 3.56.0 (the release the web path data comes from, so web and app shapes are identical). All 17 call-site files under lib/ (the 16 that used the old icon pack plus the one that used the Cupertino glyph), the design-system file astr_widgets.dart and the two test files use TablerIcons only; ionicons is gone from pubspec.yaml; cupertino_icons is gone only if nothing still uses it."
    - "lib/core/design/astr_widgets.dart equals website/content/flutter/astr_widgets.dart byte for byte (token_mirror_test), and the site was changed first."
    - "On a native (AOT) release build the Tabler outline font is subset to the glyphs the app references (kilobytes, not the 2 MB original). The unused filled font ships whole (about 300 KB) and is reported, not hidden. A web (dart2js) build does not subset it, and that is reported too."
    - "Every gate that was run is reported with its result; every gate that was not run is reported as not run. No production service is called."
  artifacts:
    - path: "website/src/components/app/app-icons.tsx"
      provides: "GlyphName (21 names plus menu, copy, check), GLYPHS as arrays of Tabler path data, Glyph drawing strokes with path-level fill none"
    - path: "website/public/licenses/tabler-icons.txt"
      provides: "Tabler Icons MIT licence and provenance for the web path data"
    - path: "website/content/flutter/astr_widgets.dart"
      provides: "Design-system source using TablerIcons for the info glyph and the Retry glyph"
    - path: "pubspec.yaml"
      provides: "tabler_icons_plus 3.56.0; ionicons removed"
    - path: "NOTICE"
      provides: "Tabler Icons and tabler_icons_plus licence entry; the old Cupertino glyph entry removed"
  key_links:
    - from: "website/src/components/app/app-icons.tsx (Glyph, GlyphName)"
      to: "every web consumer (tiles, buttons, fields, rows, nav bar, docs shell)"
      via: "GlyphName type, checked by tsc; colour by the stroke rules in app-ui.css"
    - from: "website/content/flutter/astr_widgets.dart"
      to: "lib/core/design/astr_widgets.dart"
      via: "byte-for-byte copy, enforced by test/core/design/token_mirror_test.dart"
    - from: "pubspec.yaml (tabler_icons_plus)"
      to: "all lib call sites"
      via: "flutter analyze fails on any TablerIcons name the package lacks"
    - from: "lib files in website/content/source/manifest.json"
      to: "website/content/source/lib copies"
      via: "node website/scripts/sync-source.mjs, verified by --check and npm run check"
---

<objective>
Switch the icon pack from Ionicons and CupertinoIcons to Tabler Icons everywhere, in the order the owner's pipeline requires: website docs and playgrounds first (the web Glyph renderer, its stylesheets, the pages, the playground code generators, the design-system Dart source), then the Flutter app (dependency, every call site under lib/ including lib/features/sky_map/, the two tests), then verification with a screenshot review.

Purpose: one icon pack, owner-approved, stroke only. The owner dislikes Ionicons. Active state is colour and glow only; no filled variants.
Output: a website commit, an app commit, a source-sync commit, and a report that states which gates ran.
</objective>

<execution_context>
@/Users/hp/Desktop/Work/Repositories/Astr/.claude/gsd-core/workflows/execute-plan.md
@/Users/hp/Desktop/Work/Repositories/Astr/.claude/gsd-core/templates/summary.md
</execution_context>

<context>
@/Users/hp/Desktop/Work/Repositories/Astr/.planning/STATE.md
@/Users/hp/Desktop/Work/Repositories/Astr/CLAUDE.md
@/Users/hp/Desktop/Work/Repositories/Astr/website/AGENTS.md
@website/src/components/app/app-icons.tsx
@website/content/flutter/astr_widgets.dart

Read website/AGENTS.md fully before editing: single source of truth, the Flutter pipeline (site, then design-system mirror, then screens), the verification order, the git rules, and the pitfalls ("Use fill: none on stroke icons inside components that set a fill on every svg", brace balance after stylesheet edits, macOS sed needs an empty argument so prefer a short Python or Node edit that asserts the text it replaces exists).

## Facts established by the planner (do not re-derive; confirm only where a task says so)

1. The star-map folder at the repository root holds only Stellarium reference binaries. Do not touch it. The owner's sky map is lib/features/sky_map/, already in the file list.
2. Web icons are not a font: GLYPHS in app-icons.tsx is a Record of filled path strings, drawn by Glyph with an evenodd fill rule. Tabler is stroke only, so Glyph must draw strokes. The glyphs are used through GlyphName by tiles, buttons, text fields, list rows, the nav bar, the info pill, the cloud bar message and the docs shell. Brand logos in store-buttons.tsx are not glyphs; leave them.
3. Stylesheet rules that set a fill on an svg and so reach glyphs (line numbers are today's): app-ui.css 104 (info pill svg), 142 (cloud bar message svg), 331 (tile svg, also carries the glow filter), 365 (button svg), 374 (glass button svg, fill is the tone), 380 (the svg[fill="none"] escape rule), 392 (selected or pressed glass svg, fill is the ink), 537 (field leading svg, fill is the muted colour), 598 (row mark svg); docs-mobile.css 26 (docs search leading svg, fill is the tone). Glyph-only rules should stop filling and colour the stroke instead; rules shared with the store badge logos keep their fill and gain a parallel .app-glyph stroke rule.
4. The docs chrome has two inline stroke icons of its own that are not on Tabler paths: the copy and copied icon in code-block.tsx and the mobile menu icon in docs-shell.tsx (stroke 2.25, off the scale). They move onto Glyph with new names copy, check, menu (menu reuses close for the open state).
5. website/content/flutter/astr_widgets.dart (the source) and lib/core/design/astr_widgets.dart (the mirror) both import CupertinoIcons directly (info glyph twice, Retry glyph three times, plus doc comments). The earlier note that the design-system files take plain IconData and only call sites change is wrong for this one file. The mirror test compares all design files byte for byte.
6. Flutter package choice, verified by the planner against the pub.dev API and the real archive: tabler_icons_plus 3.56.0 (publisher deveji.com, MIT, 160 of 160 pub points, SDK ^3.0.0 and Flutter 3.0.0 or newer, Dart and TTF only, no native code, built from @tabler/icons-webfont 3.56.0, class TablerIcons with camelCase static const IconData, outline names plain and filled names suffixed Filled). Every icon name in the map below exists in it. tabler_icons_next draws with flutter_svg (not IconData) so it does not fit the IconData components. flutter_tabler_icons 1.43.0 is older (2024), snake_case, and shapes differ from the web release. Pin tabler_icons_plus exactly (it republishes daily and pubspec.lock is git-ignored, so the exact pin is the only control).
7. Tree-shaking, verified by the planner on a throwaway app with the same package: a native macOS AOT release build shrank tabler-icons.ttf from 1,987,460 to 1,416 bytes for 3 icons; the unused tabler-icons-filled.ttf (300,436 bytes) ships whole. A web release build shrank the same font only 9 percent (1.8 MB left) because const_finder reports nearly all codepoints on that path. Flutter's own font-subset tool subsets the font correctly. Flutter 3.35.1 and Xcode 26.5 are installed; the Android toolchain is broken (cmdline-tools missing), so use iOS or macOS for the app build check, not apk. The "was tree-shaken" log line is printed by web builds but not by this macOS build, so verify by the size of the built font file.
8. Icon map. Old name on the left (the mapping rule: filled and outline pairs collapse to the one Tabler stroke icon; none of this may be reintroduced as a filled variant).

| Old constant | New TablerIcons name |
| --- | --- |
| Ionicons.close | x |
| Ionicons.chevron_back | chevronLeft |
| Ionicons.chevron_forward | chevronRight |
| Ionicons.home | home |
| Ionicons.planet, planet_outline | planet |
| Ionicons.calendar | calendar |
| Ionicons.settings | settings |
| Ionicons.location | mapPin |
| Ionicons.map | map |
| Ionicons.open_outline | externalLink |
| Ionicons.information_circle_outline | infoCircle |
| Ionicons.moon, moon_outline | moon |
| Ionicons.refresh | refresh |
| Ionicons.water_outline | droplet |
| Ionicons.thermometer_outline | temperature |
| Ionicons.eye | eye |
| Ionicons.shield_checkmark_outline | shieldCheck |
| Ionicons.document_text_outline | fileText |
| Ionicons.create, create_outline | pencil |
| Ionicons.pin, pin_outline | pin |
| Ionicons.trash | trash |
| Ionicons.add | plus |
| Ionicons.ellipsis_horizontal | dots |
| Ionicons.search, search_outline | search |
| Ionicons.locate, locate_outline | currentLocation |
| Ionicons.sunny_outline | sun |
| Ionicons.git_network, git_network_outline | hierarchy |
| Ionicons.star_outline | star |
| Ionicons.cloud_outline | cloud |
| Ionicons.sparkles_outline | sparkles |
| Ionicons.phone_portrait_outline | deviceMobile |
| Ionicons.arrow_up_outline | arrowUp |
| CupertinoIcons.arrow_counterclockwise | rotate (Tabler rotate is the counter-clockwise arrow; its path ends with the arrowhead at the lower right after a counter-clockwise sweep) |
| CupertinoIcons.info_circle | infoCircle |

Two call sites used a filled and an outline constant to show state: location_options_sheet.dart (pin and unpin, the row label already says which) and sky_map_screen.dart (constellations tile, which already passes selected). Both collapse to one constant with no conditional; the state is shown by the label and by the tile's selected colour and glow.

Material constants used as placeholders in doc snippets and playground generators map to: Icons.nightlight_round to moon, Icons.cloud to cloud, Icons.bar_chart to chartBar, Icons.explore to compass, Icons.search to search, Icons.place to mapPin, Icons.close to x, Icons.refresh to refresh, Icons.arrow_back to chevronLeft (the web back glyph is chevron-left). Where a snippet's name is not listed, use the Tabler icon matching the glyph that snippet's own web preview draws. In playground.tsx the highlight rows build the icon name from the web glyph name; emit it as TablerIcons.moon and TablerIcons.planet.

9. Web glyph map (GlyphName, then the Tabler outline file under icons/outline, then the TablerIcons name that is its Flutter twin):

| GlyphName | Tabler file | Flutter twin |
| --- | --- | --- |
| info-circle | info-circle | infoCircle |
| moon | moon | moon |
| cloud | cloud | cloud |
| graph | chart-bar | chartBar |
| search | search | search |
| compass | compass | compass |
| layers | stack-2 | stack2 |
| telescope | telescope | telescope |
| home | home | home |
| planet | planet | planet |
| calendar | calendar | calendar |
| settings | settings | settings |
| map | map | map |
| pin | map-pin | mapPin |
| chevron-left | chevron-left | chevronLeft |
| chevron-right | chevron-right | chevronRight |
| star | star | star |
| play | player-play | playerPlay |
| pause | player-pause | playerPause |
| replay | rotate | rotate |
| close | x | x |
| menu (new) | menu-2 | not used in Flutter |
| copy (new) | copy | not used in Flutter |
| check (new) | check | not used in Flutter |

All of these files exist at https://cdn.jsdelivr.net/npm/@tabler/icons@3.56.0/icons/outline/NAME.svg and contain only path elements (the first path of every file is the invisible 24 by 24 bounding box with stroke none; skip it).

## Git rules for this plan
- Stage explicit paths only; never git add -A. The tree has unrelated dirty planning files. Never stage or edit the root CLAUDE.md (its dependency list still mentions the old pack; leave it and report it). Do not stage pubspec.lock (git-ignored). .planning is not committed.
- Three commits, in this order, never mixed: (A) website files, (B) repository-root app files (pubspec.yaml, NOTICE, lib, test), (C) the synced copies under website/content/source. A fourth website commit only if Task 3 finds a defect to fix.
- No production calls. The Cloudflare Worker /health scans millions of rows; nothing here may call it or any other remote service. The only network use is pub.dev, the jsDelivr icon files, and servers started on 127.0.0.1.
</context>

<tasks>

<task type="tracer">
  <name>Task 1: Website, Tabler glyphs end to end (renderer, stylesheets, licence, chrome icons, pages, playgrounds, design-system source)</name>
  <files>website/src/components/app/app-icons.tsx, website/src/components/app/app-ui.css, website/src/components/docs/docs-mobile.css, website/src/components/docs/code-block.tsx, website/src/components/docs/docs-shell.tsx, website/src/components/app/playground.tsx, website/src/components/app/component-playgrounds.tsx, website/content/components/nav-bar.mdx, website/content/components/highlights.mdx, website/content/components/cloud-bar.mdx, website/content/components/moon-card.mdx, website/content/components/conditions-card.mdx, website/content/components/pill.mdx, website/content/components/status.mdx, website/content/components/icon-tile.mdx, website/content/components/button.mdx, website/content/components/text-field.mdx, website/content/flutter/astr_widgets.dart, website/public/licenses/tabler-icons.txt, website/public/licenses/cupertino-icons.txt</files>
  <read_first>website/AGENTS.md, website/src/components/app/app-icons.tsx, website/src/components/app/app-ui.css (the svg rules listed in context fact 3), website/src/components/docs/docs-mobile.css, website/src/components/docs/store-buttons.css and store-buttons.tsx (to see which fills the brand logos need), website/src/components/docs/code-block.tsx, website/src/components/docs/docs-shell.tsx, website/content/flutter/astr_widgets.dart (the five icon call sites and two doc comments), website/content/components/icon-tile.mdx</read_first>
  <action>
This is the tracer: one path from Tabler source data through the renderer and stylesheets into a built docs page, proven by the production build, before the app follows. The site is the source of truth, so none of the app work starts until this task is committed. Implements the owner decisions: Tabler everywhere, stroke only, active state by colour and glow only, website docs and playgrounds first.

1. Fetch and extract glyph data. In a temporary directory outside the repository (mktemp -d), download every Tabler file named in context fact 9 from the pinned jsDelivr URL with curl, and stop if any download is not HTTP 200. Write a one-off Node script in that directory (never committed) that reads each file, drops the bounding-box path, asserts every remaining drawing element is a path with a d attribute (a circle, rect, line, polyline, ellipse, g, script or style element stops the task and is reported), and prints one TypeScript array literal per glyph. Do not run npm install for @tabler/icons or anything else; no package is installed by this task.

2. Rewrite website/src/components/app/app-icons.tsx. Extend GlyphName with menu, copy and check. Change GLYPHS to a Record from GlyphName to a readonly array of strings, one entry per Tabler path, pasted verbatim (no reformatting or optimising of the path strings). Replace the old header comment about filled solid shapes and the two comments that cite the Cupertino font with one provenance comment: Tabler Icons 3.56.0 outline, MIT, public/licenses/tabler-icons.txt, stroke 2 on a 24 grid with round caps and joins, the Flutter app uses the same release through tabler_icons_plus. Glyph keeps its name, signature and export. It renders an svg with className app-glyph, viewBox 0 0 24 24, fill none, stroke currentColor, strokeWidth 2, round line caps and joins, aria-hidden, containing one path per entry with key set to the path string and its own fill none. The path-level fill none is the point: a stylesheet fill rule on the svg is inherited, and an attribute on the path beats inheritance, so no rule at any selector can fill a glyph. Remove the old evenodd fill-rule prop. Leave AppIconTile, AppButton and every other export unchanged. Names stay as they are (pin now draws Tabler map-pin, replay draws rotate, close draws x).

3. Stylesheets, using only tokens (no hex, no rgb, no pixel literal). In app-ui.css: remove the fill declarations from the glyph-only rules (info pill svg, cloud bar message svg, tile svg keeping its glow filter, row mark svg); change the field leading svg rule to colour the stroke with the same muted value instead of the fill; add one short comment near the stroke-icon rule saying glyphs are Tabler outlines whose paths carry fill none, so colour is the stroke and it follows currentColor unless a rule says otherwise. For the button rules, read store-buttons.css first: keep a fill declaration only where a brand logo still needs it, and add parallel rules that target the app-glyph class (glass button glyph stroke is the tone; selected or pressed glass glyph stroke is the ink). The default filled and outline buttons need no stroke rule because the glyph defaults to currentColor. In docs-mobile.css change the docs search leading svg rule from filling to stroking with the tone. After each stylesheet edit check that braces balance; do not delete blocks with a script without that check.

4. Docs chrome icons. In code-block.tsx replace the inline copy and copied svg with Glyph using copy and check. In docs-shell.tsx replace the inline menu svg with Glyph using menu while closed and close while open (same spot, same stroke). Keep every class, aria attribute and handler as it is. Drop the width, height and 2.25 stroke literals that go with the removed svgs.

5. Licence files. Create website/public/licenses/tabler-icons.txt: a two-line provenance header (Tabler Icons 3.56.0 outline path data used by the web glyphs, and the app uses the same release through tabler_icons_plus 3.56.0; source https://github.com/tabler/tabler-icons) followed by the MIT licence text fetched verbatim from https://cdn.jsdelivr.net/npm/@tabler/icons@3.56.0/LICENSE. Delete website/public/licenses/cupertino-icons.txt with git rm (nothing from that font remains on the site).

6. Pages and playgrounds. Using the maps in context facts 8 and 9, replace every old-pack or Material icon name in Flutter snippets and prose under website/content/components and the generators in website/src/components/app/playground.tsx and component-playgrounds.tsx with the matching TablerIcons name. Find every site with a recursive grep for the old pack names and for Material icon constants across those paths (exclude website/content/source, which the sync overwrites in commit C). Pages with known sites: nav-bar, highlights, cloud-bar, moon-card, conditions-card, pill, status, icon-tile, button, text-field; playground.tsx (the ICONS lookup, the AstrBusyAction retry line, the nav bar and top bar generators, the highlight rows, the button and tile generators) and component-playgrounds.tsx (the calendar, focus ring, screen header, list row and sheet generators). Update each Design tokens "what the app uses today" cell and sentence that named the old packs. Do not change any symbol name that a page excerpts by name (AppIconTile, Glyph, AppButton and the rest stay).

7. State the system's icon rule on the site, once, where glyphs are defined. On website/content/components/icon-tile.mdx add one short DocNote in Implementation and one row in the Design tokens table (four columns: role, CSS token, Dart token, what the app uses today). Content: glyphs are Tabler Icons (MIT), outline only, stroke 2 on a 24 grid with round caps and joins, never filled; a selected or pressed state changes the colour and the glow, never the glyph; Flutter uses TablerIcons from tabler_icons_plus. Plain factual British English, no marketing wording. Mark it as the owner's decision of 8 December 2026.

8. Design-system source. In website/content/flutter/astr_widgets.dart replace the Cupertino-only import with a plain import of package:tabler_icons_plus/tabler_icons_plus.dart placed in alphabetical order among the package imports (the analyzer enforces directives_ordering), replace the two info glyphs with TablerIcons.infoCircle and the three Retry glyphs with TablerIcons.rotate, and reword the two doc comments that describe "the one Cupertino glyph of that shape" so they say Retry holds TablerIcons.rotate, the counter-clockwise arrow the web draws as its replay glyph (Tabler rotate), and the bar's message uses TablerIcons.infoCircle. Change nothing else in the file. The app's mirror is copied from this file in Task 2.

9. Run the verify chain, fix what it finds, then commit (A) with explicit paths: git add the files listed above (and the deleted licence) and commit with a clear message such as "Switch the website icon set to Tabler". Report each command's result.
  </action>
  <verify>
    <automated>(cd website && npx tsc --noEmit && npm run lint) && node -e "const fs=require('fs');for(const f of ['website/src/components/app/app-ui.css','website/src/components/docs/docs-mobile.css']){const s=fs.readFileSync(f,'utf8');const o=(s.match(/\{/g)||[]).length,c=(s.match(/\}/g)||[]).length;if(o!==c){console.error('unbalanced braces',f,o,c);process.exit(1)}}" && ! grep -rIEq 'Ionicon[s]|CupertinoIcon[s]|cupertino_icon[s]|cupertino-icon[s]' website/src website/content website/public --exclude-dir=source && ! grep -rIEq '(^|[^A-Za-z])Icons\.[a-z_]+' website/src/components/app website/content/components && ! grep -Eq 'fill-?[Rr]ule' website/src/components/app/app-icons.tsx && grep -q 'strokeWidth={2}' website/src/components/app/app-icons.tsx && grep -q 'TablerIcons.infoCircle' website/content/flutter/astr_widgets.dart && test -f website/public/licenses/tabler-icons.txt && (cd website && npm run build) && grep -rlq 'app-glyph' website/.next/server/app/components</automated>
  </verify>
  <done>Every web glyph is Tabler outline path data drawn as strokes with no fill, in the roles listed in the truths. The two docs chrome icons use Glyph. The licence file is added and the old one removed. No page, generator or design-system source under website/ (outside content/source) names an old pack or a Material icon constant, and snippets name TablerIcons. The icon rule is documented on the Icon tile page. tsc, lint, the brace check and the webpack production build pass and the built component pages contain the app-glyph svg. Commit (A) exists with explicit paths only.</done>
</task>

<task type="auto">
  <name>Task 2: App, add tabler_icons_plus, swap every call site, mirror the design file, remove the old packs, prove tree-shaking, sync source</name>
  <files>pubspec.yaml, NOTICE, lib/core/design/astr_widgets.dart, lib/app/router/night_picker_sheet.dart, lib/app/router/scaffold_with_nav_bar.dart, lib/features/catalog/presentation/screens/object_detail_screen.dart, lib/features/catalog/presentation/widgets/celestial_trivia_card.dart, lib/features/catalog/presentation/widgets/object_list_item.dart, lib/features/catalog/presentation/widgets/visibility_graph_widget.dart, lib/features/context/presentation/widgets/location_sheet.dart, lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart, lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart, lib/features/dashboard/presentation/widgets/highlights_feed.dart, lib/features/profile/presentation/profile_screen.dart, lib/features/profile/presentation/screens/add_location_screen.dart, lib/features/profile/presentation/screens/locations_screen.dart, lib/features/profile/presentation/widgets/location_options_sheet.dart, lib/features/sky_map/sky_map_screen.dart, lib/features/sky_map/sky_object_sheet.dart, lib/features/sky_map/sky_search.dart, test/core/design/astr_widgets_test.dart, test/features/catalog/presentation/widgets/celestial_trivia_card_test.dart, website/content/source/lib/**</files>
  <read_first>website/AGENTS.md (Flutter section), pubspec.yaml, lint_rules.yaml (directives_ordering, depend_on_referenced_packages), test/core/design/token_mirror_test.dart, test/features/catalog/presentation/widgets/celestial_trivia_card_test.dart, lib/features/profile/presentation/widgets/location_options_sheet.dart, lib/features/sky_map/sky_map_screen.dart (the constellations tile), NOTICE (the Cupertino section)</read_first>
  <action>
Implements the owner decisions: Tabler in the app, sky map included, stroke only (filled and outline pairs collapse), website first (Task 1 is already committed). The icon map is in context fact 8.

1. Pre-adoption check, before touching the project. Into a temp directory download https://pub.dev/api/archives/tabler_icons_plus-3.56.0.tar.gz and confirm: the archive lists no android, ios, macos, linux or windows folders and no native library files; LICENSE is MIT; and every TablerIcons name in the map (the right-hand column of context fact 8, plus playerPlay, playerPause, chartBar, stack2, telescope, compass) exists in lib/tabler_icons_plus.dart as a static const IconData. If any name is missing or the archive has native code, stop and report; do not substitute another package without the owner.

2. Dependency. Edit pubspec.yaml by hand: add tabler_icons_plus at exactly 3.56.0 (no caret), remove the ionicons line, then run flutter pub get. Do not touch cupertino_icons yet.

3. Mirror. Copy website/content/flutter/astr_widgets.dart over lib/core/design/astr_widgets.dart with cp and confirm with cmp. Do not edit the app copy by hand.

4. Call sites. Write a one-off script in a temp directory (never committed; Python with assertions, not sed) holding the context fact 8 map. For each of the 17 lib files (every file in the list except pubspec.yaml, NOTICE, astr_widgets.dart and the tests), replace each old constant by its mapped name, failing loudly on any old constant that has no mapping and on any file whose replacement count differs from a count taken before editing. In each file remove the old-pack import line and add import 'package:tabler_icons_plus/tabler_icons_plus.dart'; at its alphabetical position among the package imports (directives_ordering is on). Where a file imported the whole Cupertino library or a show-list only for the old Cupertino glyph, remove that import once nothing else in the file uses Cupertino (the analyzer reports unused imports; keep the import where other Cupertino symbols remain). Then hand-edit the two collapsed state pairs described in context fact 8 so each is one constant with no conditional. Do not reformat files with dart format; keep the existing style on untouched lines.

5. Tests. In test/core/design/astr_widgets_test.dart replace the old Cupertino glyph references with TablerIcons names and fix the import. In test/features/catalog/presentation/widgets/celestial_trivia_card_test.dart replace the old information glyph with TablerIcons.infoCircle. Two glyphs that used to differ now share one icon (the trivia card's own info tile and the info pill a card can show), so if a finder now matches more than one widget, narrow it by ancestor or by the tile's label (for example the tile named Show trivia); never weaken an assertion or delete one. Do not edit any other test to make it pass.

6. Old packs. If a recursive grep of lib and test finds no remaining use of the Cupertino glyph class and no Cupertino widget that draws its own icon, remove cupertino_icons from pubspec.yaml and run flutter pub get again. If the release build later warns that a Cupertino icon font is expected but missing, restore the dependency and report why. NOTICE: replace the Cupertino glyph section with a Tabler Icons section (web path data from Tabler Icons 3.56.0 by Pawel Kuna, MIT; the Flutter app uses the same release through tabler_icons_plus 3.56.0, publisher deveji.com, MIT; Flutter subsets icon fonts at build time so only referenced glyphs ship; sources https://github.com/tabler/tabler-icons and https://pub.dev/packages/tabler_icons_plus) with the MIT text taken verbatim from the package's LICENSE (it carries both copyright lines). Keep the generic line that Dart and Flutter packages keep their own licences.

7. Analyse and test. Run flutter analyze on the changed directories (see verify) and report every issue located in a changed file; pre-existing issues in untouched files are reported, not fixed. Run the targeted tests, then the full flutter test; if the full run fails, show for each failure whether it involves an icon or a changed file, and never edit a test to hide a failure.

8. Tree-shake proof on a native release build. Run flutter build ios --release --no-codesign from the repository root, then list every tabler font in the built output with find build/ios -name 'tabler-icons*.ttf' -exec ls -l {} + and record the sizes. Pass means the outline font is under 100000 bytes (about 36 icons subset). The unused filled font stays about 300 KB; report it as a known cost. Never pass --no-tree-shake-icons. If the iOS build cannot finish for a reason unrelated to icons (report the real error text), reproduce the proof in a throwaway app: create a temp directory app with flutter create --empty --platforms macos, add tabler_icons_plus 3.56.0, reference three TablerIcons constants, run flutter build macos --release, and list the built font sizes the same way. If the outline font is not subset, stop and report; do not fall back silently.

9. Commit (B) with explicit paths: pubspec.yaml, NOTICE, the 18 lib files (including lib/core/design/astr_widgets.dart) and the two test files, with a message such as "Switch the app icon set to Tabler". pubspec.lock is git-ignored, so do not stage it; say so in the report. Do not stage ios build side effects; check git status afterwards and leave unrelated paths alone.

10. Sync. Run node website/scripts/sync-source.mjs (the manifest copies the changed lib files into website/content/source), then node website/scripts/sync-source.mjs --check, and commit (C) with only website/content/source paths, message such as "Sync source copies after the icon switch".
  </action>
  <verify>
    <automated>grep -Eq '^[[:space:]]+tabler_icons_plus: 3\.56\.0[[:space:]]*$' pubspec.yaml && ! grep -Eq '^[[:space:]]+ionicon[s]:' pubspec.yaml && ! grep -rIEq 'Ionicon[s]|CupertinoIcon[s]' lib test && cmp website/content/flutter/astr_widgets.dart lib/core/design/astr_widgets.dart && flutter analyze lib/app lib/core/design lib/features/catalog lib/features/context lib/features/dashboard lib/features/profile lib/features/sky_map test/core/design test/features/catalog/presentation/widgets && flutter test test/core/design test/app test/features/catalog/presentation/widgets/celestial_trivia_card_test.dart && node website/scripts/sync-source.mjs --check && test "$(find build/ios -name tabler-icons.ttf -path '*flutter_assets*' -exec stat -f %z {} \; | head -1)" -lt 100000</automated>
  </verify>
  <done>tabler_icons_plus is pinned at 3.56.0 and ionicons is gone (cupertino_icons gone too, or kept with the reason reported). All 17 call-site files under lib/, the design-system file and the two tests use TablerIcons only; the sky map files are among them. The app's astr_widgets.dart equals the site's byte for byte. flutter analyze shows no issue in a changed file; the targeted tests and the full suite results are reported with any failure traced. The native release build shows the outline font subset under 100000 bytes and the filled font size is reported. Commit (B) and commit (C) exist with explicit paths only.</done>
</task>

<task type="auto">
  <name>Task 3: Full website gates and a screenshot review at desktop and narrow width</name>
  <files>website/src/components/app/app-ui.css</files>
  <read_first>website/AGENTS.md (Workflow and Pitfalls sections), website/scripts/check-docs.mjs (the httpChecks function, to confirm --http prod starts a local server only)</read_first>
  <precondition>No next dev process is running against website/.next: ps shows none. A production build must not run into the output folder while a dev server uses it; if one is running, do not build, report the builds as not run, and stop.</precondition>
  <action>
Verification, with a fix only if the screenshots show a defect. No production service is called; --http prod starts a local next start on 127.0.0.1:3107 and stops it, and any screenshot server started here is bound to 127.0.0.1 and stopped by whoever started it.

1. Run the website gates in the order AGENTS.md requires, from website/, each as its own reported step: npx tsc --noEmit, npm run lint, npm run build, npm run build:turbo, npm run check, then npm run check -- --http prod. Report each result as run or not run. The two builds both matter (the stylesheet can pass one bundler and fail the other).

2. Screenshots. After the builds, start next start on 127.0.0.1 port 3109 (only if nothing else holds it), and capture with headless Chrome (/Applications/Google Chrome.app/Contents/MacOS/Google Chrome with --headless=new, --screenshot to a path under .planning/quick/261208-ilo-switch-icon-pack-from-ionicons-cupertino/shots/, --window-size 1440 by 1000 for desktop and 520 by 1000 for narrow, the narrowest the headless browser allows being about 500). Pages: /components/icon-tile, /components/button, /components/text-field, /components/nav-bar, /components/pill, /components/status, and /components/cloud-bar, plus any page showing the docs search and the code Copy button. At the narrow width the docs mobile menu tile must show. Open each image with the Read tool and review it: strokes visible at the tile glyph size (13 on the small tile, 21 on the medium), the tile glow still reads, a selected tile glyph is the ink on the tone fill, a glass button glyph takes the tone, the text field's leading glyph is muted, the info pill and cloud bar message glyphs match the text, the search glyph and Copy button are drawn, no glyph appears as a filled blob, nothing is clipped. Stop the server you started.

3. If a screenshot shows a defect (a filled glyph, a wrong colour, a lost glow, a clipped stroke), fix it in website/src/components/app/app-ui.css using tokens only, keep braces balanced, re-run steps 1 and 2 for the affected pages, and commit the fix as a separate website commit with an explicit path. If no defect shows, change nothing.

4. Write the summary the plan's output section names, stating plainly: which gates ran and their results; which did not run; the font sizes from Task 2; that the Flutter app screens (the shell, the sheets, the sky map) were covered by analyzer and widget tests but not looked at on a simulator or device in this task; and the open items (root CLAUDE.md still lists the old dependency and is the owner's to edit; docs/phase-10-reconciliation.md still describes the old glyph as history; pubspec.lock is git-ignored so the exact pin lives in pubspec.yaml).
  </action>
  <verify>
    <automated>(cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod) && test -n "$(ls .planning/quick/261208-ilo-switch-icon-pack-from-ionicons-cupertino/shots/*.png 2>/dev/null)"</automated>
    <human-check>Owner: open the screenshots in .planning/quick/261208-ilo-switch-icon-pack-from-ionicons-cupertino/shots/ (desktop 1440 and narrow 520) and confirm the Tabler stroke glyphs look right on tiles, buttons, fields and the nav bar. Then run the app on a device or simulator and look at the shell, a sheet, and the Sky Map screen, since only the analyzer and widget tests covered them here.</human-check>
  </verify>
  <done>The six website gates are each reported as run with their result (or not run with the reason). Screenshots at desktop and narrow width exist and were reviewed, defects fixed or none found. The summary states honestly what was and was not verified, including that the Flutter screens were not looked at on a device.</done>
</task>

</tasks>

<threat_model>
## Trust Boundaries

| Boundary | Description |
|----------|-------------|
| pub.dev to the app build | A third-party package (tabler_icons_plus) and its two font files enter the shipped app |
| jsDelivr to website source | Third-party SVG path data is copied into app-icons.tsx and rendered in every docs page |
| Developer machine to local servers | next start and a screenshot server run on 127.0.0.1 only |

## STRIDE Threat Register

Threat IDs continue after the highest T-{phase}-NN of any existing plan in this phase; this quick task has no earlier register, so numbering starts at 01 under the quick-task prefix.

| Threat ID | Category | Component | Severity | Disposition | Mitigation Plan |
|-----------|----------|-----------|----------|-------------|-----------------|
| T-ilo-01 | Tampering | tabler_icons_plus dependency (small publisher, republished daily, pubspec.lock git-ignored) | high | mitigate | Pin exactly 3.56.0 in pubspec.yaml; Task 2 step 1 downloads the archive and confirms no native code, MIT licence and publisher deveji.com before adoption; the package is Dart plus two TTF files only; no caret so a later release cannot arrive on pub upgrade |
| T-ilo-02 | Tampering | SVG path data copied from jsDelivr into app-icons.tsx | medium | mitigate | URL pinned to @tabler/icons@3.56.0; the extraction script asserts every element is a path with a d attribute (script, style, g or foreignObject stops the task); data is rendered through React props, never injected as HTML |
| T-ilo-03 | Denial of service | Unused tabler-icons-filled.ttf ships whole in native builds (about 300 KB) and web builds do not subset the outline font (about 1.8 MB) | low | accept | Measured and reported; native size cost is small against the bundled ephemeris and database; the app targets iOS and Android; revisit only if the web build is shipped |
| T-ilo-04 | Information disclosure | Any call to a remote production service during verification | medium | mitigate | The plan forbids the Cloudflare Worker and every remote service; the only network use is pub.dev, jsDelivr icon files and 127.0.0.1 servers; check --http prod is local |
| T-ilo-SC | Tampering | npm/pip/cargo installs | high | mitigate | No npm, pip or cargo package is installed by this plan (icon sources are fetched as pinned files with curl and nothing from them is executed). If an executor believes @tabler/icons must be installed, stop and return to the planner: a package-legitimacy checkpoint is required first. The one pub dependency is covered by T-ilo-01 |
</threat_model>

<verification>
Overall, in order:
1. Website: npx tsc --noEmit, npm run lint, npm run build, npm run build:turbo, npm run check, npm run check -- --http prod (all from website/).
2. App: flutter analyze (changed directories), targeted flutter test, full flutter test, native release build and font size check.
3. Mirror and sync: cmp of the design-system file, node website/scripts/sync-source.mjs --check, and test/core/design/token_mirror_test.dart inside the targeted run.
4. Screenshots at 1440 and 520 wide reviewed; Flutter screens flagged for owner review on a device.
Anything not run is reported as not run.
</verification>

<success_criteria>
- Web glyphs are Tabler strokes, no fill, same colour roles, glow intact; docs chrome icons on the same set.
- No old-pack or Material icon name remains in the website outside the synced mirror (which commit C refreshes) or in lib and test.
- tabler_icons_plus 3.56.0 is the only icon dependency; the design-system mirror is byte-identical; NOTICE and the website licence file carry the Tabler MIT text.
- A native release build subsets the outline font; costs and the web build limitation are reported.
- Active state is colour and glow only; no filled variant anywhere.
- Commits A, B and C exist, each staged by explicit path, no unrelated planning or owner files included.
</success_criteria>

<output>
Create `.planning/quick/261208-ilo-switch-icon-pack-from-ionicons-cupertino/261208-ilo-SUMMARY.md` when done
</output>
