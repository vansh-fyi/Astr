---
phase: 19-forecast-and-migrated-screen-acceptance
reviewed: 2026-12-29T00:00:00Z
depth: standard
files_reviewed: 45
files_reviewed_list:
  - docs/astr_sky_synthesis.md
  - docs/next-steps.md
  - docs/runtime-contracts.md
  - docs/session-handoff.md
  - lib/core/design/astr_widgets.dart
  - lib/features/catalog/presentation/screens/catalog_screen.dart
  - lib/features/context/domain/entities/observer_timezone.dart
  - lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart
  - lib/features/dashboard/data/datasources/open_meteo_weather_service.dart
  - lib/features/dashboard/data/repositories/cached_air_quality_repository.dart
  - lib/features/dashboard/data/repositories/cached_weather_repository.dart
  - lib/features/dashboard/domain/logic/sky_verdict.dart
  - lib/features/dashboard/presentation/providers/air_quality_provider.dart
  - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
  - lib/features/dashboard/presentation/widgets/air_quality_words.dart
  - lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
  - lib/features/profile/presentation/providers/tos_provider.dart
  - lib/features/profile/presentation/providers/user_locations_provider.dart
  - lib/features/profile/presentation/screens/add_location_screen.dart
  - lib/features/profile/presentation/screens/tos_screen.dart
  - test/app/router/startup_routing_test.dart
  - test/core/design/astr_widgets_test.dart
  - test/features/catalog/presentation/screens/objects_acceptance_states_test.dart
  - test/features/context/domain/observer_timezone_test.dart
  - test/features/context/presentation/widgets/location_sheet_test.dart
  - test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart
  - test/features/dashboard/data/repositories/cached_weather_repository_test.dart
  - test/features/dashboard/domain/logic/sky_verdict_test.dart
  - test/features/dashboard/presentation/pages/home_screen_states_test.dart
  - test/features/dashboard/presentation/providers/air_quality_provider_test.dart
  - test/features/dashboard/presentation/providers/night_sky_state_test.dart
  - test/features/dashboard/presentation/widgets/air_quality_words_test.dart
  - test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart
  - test/features/forecast/presentation/forecast_night_rows_test.dart
  - test/features/forecast/presentation/forecast_screen_states_test.dart
  - test/features/profile/presentation/screens/locations_states_test.dart
  - test/features/profile/presentation/screens/tos_screen_test.dart
  - test/features/splash/presentation/splash_terms_states_test.dart
  - test/helpers/real_fonts.dart
  - website/content/components/conditions-card.mdx
  - website/content/components/forecast-day-row.mdx
  - website/content/components/moon-card.mdx
  - website/content/components/toast.mdx
  - website/content/components/visibility-card.mdx
  - website/content/sky-states.mdx
  - website/content/weather-clouds.mdx
  - website/src/components/app/app-ui.css
  - website/src/components/app/app-widgets.tsx
findings:
  critical: 0
  warning: 1
  info: 5
  total: 6
status: issues_found
---

# Phase 19: Code Review Report (gap plans 19-36 to 19-41)

**Reviewed:** 2026-12-29
**Depth:** standard
**Files Reviewed:** 45
**Status:** issues_found

## Summary

I reviewed the gap-closure diff since `9751fc77`. It covers the weather window ending at local noon of day+11, the
air-quality `requestableEnd` and `firstAerosolDefaulted`, `isNightRated` counting from the place's civil date, the
`AstrCardPair` stack and `AstrEventTimes` two-by-two forms, the Add location outcomes, the Terms failure toast, the
failed saved-places read, and the matching website mirrors.

I traced each production change against its callers and checked these points:

- `weatherWindow` consumers (`_withinWindow`, `_complete`, `weatherSupportedWindowProvider`). The 516-hour window fits
  inside the 12 forecast days and 11 past days the request asks for. The AQ cap of 400 hours holds (11 past plus 5
  forecast days is 384).
- The AQ `requestableEnd` is the local midnight after `forecast_days` (5) days, and the provider's error arm and
  `evaluate` share one `_beyond` rule.
- The 12 forecast days the weather request asks for do cover the noon of day+11 that the window now ends on.
- `userLocationsNotifierProvider` now surfaces an `AsyncError`. Every reader (`location_sheet`, `locations_screen`) has
  an error arm, and `add_location_screen` was switched to `valueOrNull`. The other callers only use `.notifier`.
- `LayoutBuilder` is not nested under any `IntrinsicHeight` or `IntrinsicWidth` in `lib`. `_AstrMiniCard`'s children
  contain none, so the new `IntrinsicHeight` wrappers cannot throw on intrinsic sizing.
- The Add location generation counter handles stale answers, clearing the field and selecting a result correctly.
- `dart analyze` reports no errors in the changed lib files. The changed test groups pass: 1333 passed, 66 skipped
  (the opt-in evidence captures).

No security issues and no production-logic defects were found. The one real defect is in test reliability: a test
file passes only in declaration order. The rest are minor.

## Warnings

### WR-01: `astr_widgets_test.dart` passes only in declaration order, because the real faces loaded by one test leak into the others

**File:** `test/core/design/astr_widgets_test.dart:1266-1272` (leak source), `:307-330` (victim), `test/helpers/real_fonts.dart:3-9`

**Issue:** `loadRealFonts` registers Satoshi and Inter through `FontLoader`. A loaded face cannot be unloaded for the
rest of the file (the helper's own header says so). Plan 19-40 calls it first in the pre-existing test "the four cells
keep a known time beside --:--" (line ~1272), in the middle of the file. Earlier tests assert exact rectangles with the
default test font (every glyph as wide as it is high).

Any order other than declaration order breaks them. I ran
`flutter test test/core/design/astr_widgets_test.dart --test-randomize-ordering-seed N`:

- Seeds 1 and 3 fail "AstrCloudBar compact the label and the group share one line, f3 then f5 apart" at line 317 with
  `Expected: <3.0>  Actual: <8.068557739257812>`.
- Seed 2 passes.
- The same test passes alone, and in file order.

The comment "a file puts the tests that need them after the ones that do not" relies on a convention that nothing
enforces. Randomised ordering, a filtered run, a new test inserted later in the file, or a test sharded away from the
loader all change what the suite measures. Both directions are possible. A Satoshi-dependent test run without its
loader (the line ~1272 test has it, but a future one may not) measures `Ahem` and gets the wrong form.

**Fix:** Give the real-face tests their own file so the font registration cannot reach the Ahem-measured tests. For
example, move the `with the real faces (plan 19-40)` group and the line ~1272 test into
`test/core/design/astr_widgets_real_faces_test.dart`, calling `loadRealFonts` in `setUpAll`:

```dart
void main() {
  setUpAll(() async => TestWidgetsFlutterBinding.ensureInitialized());
  // each testWidgets still calls `await loadRealFonts(tester)`; the leak is now confined to this file
}
```

`home_screen_states_test.dart` also uses the helper, but every test in it is real-face or font-agnostic. It passed under
seeds 1 to 4.

## Info

### IN-01: Real-face tests hard-fail on any checkout without the git-ignored Satoshi files

**File:** `test/helpers/real_fonts.dart:25-33`

**Issue:** `assets/fonts/Satoshi-*.ttf` is git-ignored because the licence forbids redistribution. `loadRealFonts` calls
`fail(...)` when a file is missing, by owner intent ("never skipped"). A fresh clone or CI runner without the font fetch
step is therefore red for the tests that call it (16 in `astr_widgets_test.dart`, plus the enlarged-text Home tests in
`home_screen_states_test.dart`). It is also the only guard for the 320-wide and 200 percent acceptance forms.

**Fix:** If CI is ever added, run `node website/scripts/fetch-fonts.mjs --app` as a prerequisite step. If the intent is
only "never silently green", make the helper `markTestSkipped` plus a visible summary line when an env var such as
`ASTR_ALLOW_NO_FONTS=1` is set, and fail otherwise.

### IN-02: Web card-pair and cell thresholds are CSS literals, not the text-size-aware rule the Flutter widget and docs describe

**File:** `website/src/components/app/app-ui.css:60-70`

**Issue:** Flutter stacks the pair when `2 * textScaler.scale(144) + 13` does not fit, so enlarged text stacks it. The CSS
wraps at the fixed `min-width: var(--spacing-f144)` (a px token), which does not grow with the browser's text zoom. The
mdx text says "at the person's text size when the text is enlarged" for the card pair. The cell container query
`@container (width < 267px)` is a literal derived from a one-off browser measurement (52.64 for MOONRISE in Satoshi
Medium at `--text-s-2`). It has no link to the font size, so a later change to that token or to the font silently
breaks parity with Flutter's measured rule. The reference behaves as designed at default size; this is a documentation
and parity gap in the preview only.

**Fix:** Express the card minimum and the cell threshold in `em` or `rem` (the query accepts `em`), for example
`@container (width < 16.7em)`, so the web preview tracks the type size. At the least, add a note in the component doc
that the web preview does not follow the text-scaler rule.

### IN-03: `UserLocationsNotifier._loadLocations` throws a `Failure` that is not an `Exception`, and `fpdart` is imported but unused

**File:** `lib/features/profile/presentation/providers/user_locations_provider.dart:2,33-38`

**Issue:** `throw failure` trips `only_throw_errors`. The analyzer reports it on this line and on five sibling lines in
the same file; the new line follows that pattern. Riverpod wraps it in `AsyncError` correctly, so behaviour is fine.
Line 2 (`package:fpdart/fpdart.dart`) is an unused import (analyzer warning). It is not new in this diff, but the file was
touched.

**Fix:** Delete the unused import. Optionally add `Failure implements Exception` project-wide, or keep the throw and
suppress the lint file-wide; do not fix one throw only.

### IN-04: `requestableEnd` fails open: an unresolvable zone returns null, which re-enables a Retry that cannot succeed

**File:** `lib/features/dashboard/presentation/providers/air_quality_provider.dart:141-149`

**Issue:** `requestableEnd` catches every error and returns null. A null end makes `_beyond` return false, so the Retry
for an hour past the request's end is offered again (the pre-fix behaviour this plan removed). This matches how
`observerTime` failures are handled elsewhere (a key must never throw), and a bad zone also breaks the whole window, so
it is unlikely to matter. It is worth a one-line comment saying so, and a debug log, because the swallowed error is
invisible.

**Fix:** Add `debugPrint('[AirQualityEligibility] zone unresolved: $e')` in the catch, or narrow the catch to the
timezone lookup error type.

### IN-05: Weather request counts remain bare literals while the AQ request got a named constant tied to the UI rule

**File:** `lib/features/dashboard/data/datasources/open_meteo_weather_service.dart:47-48`

**Issue:** `forecast_days: 12` and `past_days: 11` carry the invariant that the last forecast day closes the night of
plus 10, which `weatherWindow` (noon of day+11) depends on. The AQ side now exposes `forecastDays` and the horizon reads
it. If the weather literal were lowered, `_complete` would report `partial` forever and Forecast would lose the +10
night, with nothing connecting the two files except a doc comment and a test that pins the literal. The invariant is
tested today (`open_meteo_weather_service_test.dart:25-26` and `observer_timezone_test.dart`), so this is
maintainability only.

**Fix:** Add `static const int forecastDays = 12; static const int pastDays = 11;` beside `getHourlyForecast` and make
`weatherWindow`'s tests assert `forecastDays - 1 >= kObservingNightRangeDays + 1`.

---

_Reviewed: 2026-12-29_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
