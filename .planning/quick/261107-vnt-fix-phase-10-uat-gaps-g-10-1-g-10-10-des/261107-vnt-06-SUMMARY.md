---
phase: quick-261107-vnt
plan: "06"
subsystem: location-sheet-and-recovery
status: complete
gap_ids: [G-10-8, G-10-7]
requirements: [UX-02, RUN-01, DOC-01, DOC-02]
tags: [location-sheet, recovery-dialog, shell-host, docs-parity]
provides:
  - "LocationSheet is a scrollable saved-place list plus a fixed footer of two equal buttons: filled Enter location manually, glass Choose last known Location (only with a stored fix), caption above naming its place and recorded age"
  - "recordedLocationAge: Recorded just now, Recorded 1 minute ago / 3 minutes ago, hours and days, singular and plural"
  - "LocationRecoveryHost: the GPS-failure state is the shared AstrDialog (required decision, stacked glass Try again above filled Choose location), mounted in the shell; the shell's inline status overlay for this state is gone"
key-files:
  created:
    - lib/features/context/presentation/widgets/location_recovery_host.dart
    - test/features/context/presentation/widgets/location_recovery_host_test.dart
    - website/content/source/lib/features/context/presentation/widgets/location_recovery_host.dart (synced copy)
  modified:
    - lib/features/context/presentation/widgets/location_sheet.dart
    - lib/app/router/scaffold_with_nav_bar.dart
    - test/features/context/presentation/widgets/location_sheet_test.dart
    - test/features/context/presentation/widgets/gps_recovery_host_test.dart
    - test/app/router/scaffold_location_label_test.dart
    - docs/runtime-contracts.md
    - website/content/components/dialog.mdx
    - website/content/components/sheet.mdx (UNTRACKED owner page, edited in place, NOT committed)
    - website/content/offline.mdx
    - website/content/source/manifest.json (own line only)
    - website/content/source/lib/.../location_sheet.dart and scaffold_with_nav_bar.dart (synced copies)
decisions:
  - "Footer scrolls inside itself past AstrLayout.minor of the screen height (Clip.none to keep the button glow). Found when the 200 percent test overflowed; AstrLayout.major still overflowed with the wide test font and would on a short phone. Documented in sheet.mdx. No new length: a share of the existing layout tokens."
  - "Sheet subtitle is Saved places, empty list status is No saved locations. Both are my wording (the plan said a subtitle for the list and an empty status); documented in sheet.mdx."
  - "Caption format is '<place> · <age>' and wraps rather than truncates at large text."
  - "The caption-to-button gap and the button gap are both AstrSpace.f8 (the documented action gap); no new size."
actuals:
  tokens: 105000
  tasks: 3
  commits: 4
plan_head_before: 08e25190957ca49c80218258ce208823f14dcd50
plan_head_after: f66c6724345e57ca8e7fdc8d4ffe5c0573f2872f
---

# Phase quick-261107-vnt Plan 06: Location sheet list-and-footer and the place-recovery dialog Summary

**The location sheet is now only a list of saved places over two equal fixed buttons, and the Home GPS failure is a centred required-decision dialog (Try again above Choose location) instead of text laid over the Home cards.**

## Owner decisions to confirm (removals and a conditional button)

1. **Removed: the Current Location row.** The sheet no longer has a row for the device fix. Explicit current-location attempts now come only from Home pull-to-refresh, the recovery dialog's Try again, and the existing reset after deleting the selected place. The Phase 10 copy rows "Use current location" is superseded for this surface by Try again.
2. **Removed: the Previous selection block** (place and date of the selection before a failed attempt). The acquisition state still keeps `previousContext` and `previousRecordedAt` as data; only the disclosure in the sheet is gone.
3. **Conditional: "Choose last known Location".** The second footer button, and the caption above the pair, show only when a stored last-known fix exists. Note for the owner: after a successful current fix the store holds that same fix, so the button can then name the place the person is already at. The plan said "only when a stored fix exists", so I did not hide it in that case.

Also removed with them (listed in the plan): the Couldn't find your location block and its Choose location button inside the sheet, the Last-known blocks, the section header SAVED LOCATIONS, the loading-GPS state, and the "Finding your location" status.

## Superseded copy rows (recorded in `docs/runtime-contracts.md`)

| Old | Now |
|---|---|
| Use last-known location (sheet) | Choose last known Location |
| Use current location (sheet row and retry CTA) | Try again (dialog); no action in the sheet |
| Add location manually (sheet row) | Enter location manually (footer button) |
| Inline "Choose location" action over Home | Choose location (dialog primary) |

Failure titles and details are unchanged (`locationRecoveryTitle`, `locationRecoveryDetail`).

## What was done

1. **Documents first (54a3a16 and f66c672).** `docs/runtime-contracts.md`: rewrote the previous-context and explicit-attempt statements, added the sheet composition, recorded-age wording, dialog contract (when shown, outcomes, return rule, entry points, queueing) and the superseded copy. `dialog.mdx`: the shell host usage, cause-based title and body, Try again, Choose location, return rule, serialisation with the GPS-off dialog. `sheet.mdx`: the exact LocationSheet composition, caption row in the tokens table. `offline.mdx`: same in its words plus a SourceExcerpt of `LocationRecoveryHost`; the manifest lists the host file.
2. **Sheet (a8edd6d).** Tests first (9 failures: removed rows still there, no footer, age wording). `LocationSheet` is now a `ConsumerWidget`: `AstrSheet` with title Location, subtitle Saved places, saved-place rows, and a footer of `AstrGlassButton` filled then glass, `wrapLabel`, f8 apart, caption in `AstrText.labelSm`. `recordedLocationAge` pluralises and reads just now under a minute. `locationIdentity`, `locationRecoveryTitle`, `locationRecoveryDetail` unchanged.
3. **Host (83deb0d).** `LocationRecoveryHost` modelled on `GpsRecoveryHost`: listens to `observerAcquisitionProvider`, presents only when the phase is fallback choice required and its route is current, one presentation loop at a time. `showAstrDialogResult` with `stackActions: true`, `dismissible: false`, Try again / Choose location. Secondary calls `refreshLocation(origin: explicitCurrent)` then re-checks; primary awaits `showObserverPickerSheet` with `LocationSheet` then re-checks after the next frame. Mounted inside `GpsRecoveryHost` in the shell; the inline overlay branch is deleted.
4. **Copies and parity (f66c672).** Synced the three source copies; website gate run.

## Verification (printed results)

| Check | Result |
|---|---|
| `flutter test test/features/context test/app test/core/design/token_guard_test.dart test/core/design/token_mirror_test.dart` | 143 passed, 0 failed |
| `location_sheet_test.dart` | 13 passed (equal button size by `getSize`, full width, order, f8 gap, caption, no removed content, both buttons on screen at 390 by 844, age wording, 200 percent) |
| `location_recovery_host_test.dart` | 10 passed (copy and order and size, no failure body, barrier and Escape and back inert, Try again explicit once and dialog returns on failure, success leaves none, picker and return rule, chosen place means no return, defers under a screen and returns, never two with the GPS-off dialog) |
| `scaffold_location_label_test.dart` shell test | passed: failure title only inside `AstrDialog`, no `AstrStatus` in the tree |
| `flutter analyze` on touched libs and tests | no errors; no warnings in my files; remaining warnings are pre-existing (`geocoding_service.dart` raw types, `astr_context_provider_test.dart`) |
| Website gate script | `RESULT: all website gates passed.` (tsc, lint, sync, `sync --check`, build, build:turbo, check, `check --http prod`: console and server log clean; 89 source copies match) |

## Deviations from Plan

**1. [Rule 1 - Bug] Footer overflow at 200 percent text.** The first sheet overflowed 177 px at 390 wide with a long last-known name. Fix: the footer is capped at `AstrLayout.minor` of the screen height and scrolls inside itself (`Clip.none` keeps the glow). Documented in `sheet.mdx`. Reason for minor over major: major still overflowed in the test and would on a 667 px phone.

**2. [Rule 3 - test harness] Spy built inside the test body.** A completer created in `setUp` lives in the real zone and never resumed under fake time; the spy is now built in the test body.

**3. [Scope] `gps_recovery_host_test.dart` shell test adjusted.** With services off the shell now holds two dialogs in turn (GPS-off reminder and place recovery); the test accepts either order and still checks one at a time.

**4. [Commit scope] `sheet.mdx` is an untracked owner page** (as in plan 02): my edits are in the working tree, not committed. It, too, already carries plan 02's footer text.

## Not verified (stated plainly)

- No real GPS-off, denied or timeout run on a device or simulator; the dialog and sheet were not looked at on a screen or in a browser. Layout is proven by widget tests with fakes at 390 by 844 using the test font (Ahem), which is wider than Satoshi.
- Visual review of the sheet and dialog at desktop and narrow width not done.
- Not reproduced elsewhere, found while testing: `AstrListRow` with both a Selected pill and a Stale pill overflows its row by 37 px at 200 percent text and 390 wide in the test font. This is the shared row's own behaviour, present before this plan, and out of scope; my 200 percent sheet test avoids the Selected pill. Worth a look in a later plan.
- No Cloudflare deploy and no production call.

## Known Stubs

None.

## Threat Flags

None new. T-vnt-14 (trap): both actions always work, Choose location opens a sheet that has manual entry, the dialog yields to any route above the shell, tests cover barrier, Escape, back and re-presentation. T-vnt-15: the host adds no acquisition state; Try again uses the notifier's existing explicit-attempt and generation rules. T-vnt-16: removals recorded above and in the contract text.

## Commits (plan base 08e2519)

- 54a3a16 docs: contract text and dialog page
- a8edd6d feat: location sheet list and footer
- 83deb0d feat: `LocationRecoveryHost` in the shell, tests
- f66c672 docs: offline page, manifest line, synced copies

## Left unstaged / uncommitted (owner hunks, untouched)

`.gitignore`, `android/gradle/wrapper/gradle-wrapper.properties`, `docs/catalogue-spec.md`, `docs/next-steps.md`, the rest of `website/content/source/manifest.json` (owner deletions of removed widgets' lines), the deleted `website/content/source/lib/...` copies, untracked `night_picker_sheet.dart` copy, the owner's other component pages and untracked pages/route folders (including `sheet.mdx` with my edits), the remaining hunks of `website/src/components/app/*`, `docs-nav.ts`, `mdx-components.tsx`, `check-docs.mjs`, `styles.css`, `android/build/`, and `.planning` files. `button.mdx` (plan 07) not touched.

## Self-Check: PASSED

- 54a3a16, a8edd6d, 83deb0d, f66c672 are ancestors of HEAD; `git rev-list --count 08e2519..HEAD` = 4.
- `location_recovery_host.dart` and its synced copy exist; gate `sync --check` matched all 89 copies.
