---
phase: quick-261107-vnt
plan: "03"
subsystem: startup
status: complete
gap_ids: [G-10-1]
requirements: [UX-02, DOC-01]
tags: [lottie-removal, native-splash, docs-parity]
provides:
  - "No Lottie file, asset entry or package remains; a guard test fails if any returns"
  - "flutter_native_splash configured with colour #000B17 (Deep Space 950) only, no image, no android_12 image"
  - "Regenerated Android and iOS launch resources hold a plain ground and no mark"
  - "screen.mdx states the native launch screen is a plain deep space ground"
key-files:
  modified:
    - website/content/components/screen.mdx (untracked owner page, edited in place, not committed)
    - pubspec.yaml
    - test/features/splash/presentation/splash_screen_test.dart
    - android/app/src/main/res/drawable/launch_background.xml
    - android/app/src/main/res/drawable-v21/launch_background.xml
    - android/app/src/main/res/values-v31/styles.xml
    - android/app/src/main/res/values-night-v31/styles.xml
    - ios/Runner/Base.lproj/LaunchScreen.storyboard
    - ios/Runner/Assets.xcassets/LaunchImage.imageset/*.png
  deleted:
    - assets/lottie/loader.json
    - assets/lottie/logo.json
    - android drawable-*/splash.png and android12splash.png (generator output, now unused)
decisions:
  - "Ground colour is deepSpace[950] = 0xFF000B17 from website/content/flutter/astr_colors.dart, no new hex"
  - "Android 12+ uses no animated icon, so the system draws the launcher icon (actual Astr icon) on the ground"
actuals:
  tokens: 30000
  tasks: 3
  commits: 2
plan_head_before: 76a02e6246ba9a34add928191e3ab32c8178acb7
plan_head_after: 41d68cc
---

# Phase quick-261107-vnt Plan 03: Remove Lottie, plain native launch ground Summary

**Lottie is gone from assets, pubspec and lockfile, and the native launch screen is regenerated as a plain Deep Space 950 (#000B17) ground with no mark, so the Flutter intro is the only place a logo appears.**

## What was done

1. **Page first (Task 1).** The Startup paragraph of `screen.mdx` now says the native launch screen is a plain deep space ground with no mark, the logo first appears in the Flutter startup, and on Android 12 and later the system also draws the launcher icon (the actual Astr icon). The "legacy mark ... open item" clause is gone. Check: `grep "plain deep space ground"` found, `grep "legacy mark"` empty.
2. **Lottie removal (Task 2, TDD).** New guard `no Lottie package, asset entry or asset directory remains` in `splash_screen_test.dart` was run first and failed (RED). Then `assets/lottie/loader.json`, `logo.json` and the directory were deleted, the `assets/lottie/` entry removed, and `flutter pub remove lottie` ran online (it removed lottie 3.3.2; `pubspec.lock` is gitignored, so it is not in the commit). Pre-check: no import or load of the package or the files in `lib`, `test`, `android/app` or `ios/Runner`. Guard now passes.
3. **Native launch screen (Task 3).** `flutter_native_splash` block reduced to `color: "#000B17"`, `android_12: color: "#000B17"`, `web: false` (no image keys). `dart run flutter_native_splash:create` regenerated resources. Result: the centre `splash` bitmap item is gone from both `launch_background.xml` files, the Android 12 styles lose `windowSplashScreenAnimatedIcon` and use `#000B17`, the `splash.png` and `android12splash.png` densities are deleted, and the background pngs are `#000B17`. Nothing in the native folders references `assets/img/logo.png`, `splash` or `android12splash`.

## Verification (printed results)

| Check | Result |
|---|---|
| Guard test before removal | failed (RED), as intended |
| `flutter pub get` | resolved |
| `flutter analyze lib` | 0 errors (many pre-existing warnings and infos in untouched files); `splash_screen_test.dart` alone: No issues found |
| `flutter test test/features/splash` | all 33 passed |
| `test ! -d assets/lottie` | true |
| pubspec greps (`000B17` present, no `image:` in the splash block) | passed |
| Website gate script | 1/8 to 8/8 all passed; `RESULT: all website gates passed.` It changed no file (`git status` identical before and after) |

## Deviations from Plan

**1. [Rule 1 - Generator output wrong for a no-image config] iOS launch files edited by hand.** With no image, `flutter_native_splash` wrote `LaunchScreen.storyboard` with a white `backgroundColor` and `LaunchImage` size 168 by 185, and wrote the three `LaunchImage*.png` as opaque black 1x1 pixels (it would show as a black dot in the centre). I replaced the three `LaunchImage*.png` with the 1x1 `#000B17` ground png (a copy of `background.png`), set the storyboard background to `#000B17` (red 0, green 0.0431, blue 0.0902) and the image size to 1 by 1. Re-running the generator will undo this; the fix has to be repeated (or the generator replaced) if the splash is ever regenerated.

**2. [Scope] Task 1 not committed.** `screen.mdx` is an untracked owner page; staging it would add the owner's whole file. Edited in place, like `sheet.mdx` in plan 02. Tasks 2 and 3 are committed, code with its tests and configuration.

No unexpected generator edits: `Info.plist`, `AndroidManifest.xml`, Gradle files and `styles.xml` outside `values-v31` and `values-night-v31` were not changed by it (the generator printed it touched `values/styles.xml`, `values-night/styles.xml` and `Info.plist` but produced no diff in them). `android/gradle/wrapper/gradle-wrapper.properties` is dirty from the owner before this plan, not from the generator, and was not staged.

## Not verified (stated plainly)

- **Native launch screen not verified on a device or simulator.** No Android or iOS build was made; no screenshot. The plain ground, the iOS hand edits and the Android 12+ launcher-icon-on-ground behaviour are unconfirmed.
- On Android 12 and later the system icon appears on the ground before Flutter draws; it should sit where the Flutter logo starts, but that alignment is unverified.
- No Cloudflare deploy and no production call. The only network use was `flutter pub remove` and the local `next start` of the gate.

## Stale documentation left for the owner or plan 09

Per the plan, `docs/runtime-contracts.md` is edited by plan 09, not here. These still describe the removed state: `docs/session-handoff.md` (says the Lottie files and package were left in place, and that the native screen shows the legacy 64 px glyph on `#0A0A0B`), `docs/phase-10-reconciliation.md` (lines 183 onward, same Lottie statement) and `docs/app_overview.md` row 98 (lists Lottie among animation libraries). `lib/constants/assets.dart` still defines an unused `logo = 'assets/img/logo.png'`; `assets/img/logo.png` itself still exists.

## Known Stubs

None.

## Threat Flags

None. T-vnt-07: git status reviewed after generation; only splash resources changed. T-vnt-08: native output stated unverified above.

## Commits (plan base 76a02e6)

- 1d1986d chore: remove Lottie assets, asset entry and package, guard test
- 41d68cc feat: native launch screen plain Deep Space 950 ground (pubspec, Android and iOS launch resources)

## Left unstaged / uncommitted

- `website/content/components/screen.mdx` (untracked owner page, carries the Task 1 edit).
- Owner's pre-dirty files untouched: `.gitignore`, `android/gradle/wrapper/gradle-wrapper.properties`, `docs/catalogue-spec.md`, `docs/next-steps.md`, `android/build/`, the many `website/` and `.planning/` changes.

## Self-Check: PASSED

- Commits 1d1986d and 41d68cc are ancestors of HEAD; `git rev-list --count 76a02e6..HEAD` = 2.
- `assets/lottie` absent; `pubspec.lock` has no lottie entry; pubspec splash block has colour keys only.
