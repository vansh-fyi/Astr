---
phase: 10-current-baseline-and-runtime-consistency
plan: "04"
subsystem: runtime
tags: [flutter, riverpod, lifecycle, geolocator, observer, interruption-lease]
status: complete
requires:
  - phase: 10-02
    provides: Typed acquisition state, LocationAttemptOrigin, DeviceLocationService.onPermissionPromptChanged hook, generation-safe acquisition
provides:
  - ObserverLifecycleController / observerLifecycleProvider as the single owner of app lifecycle signals
  - kResumeReacquireThreshold = 5 minutes with equality resetting (4:59.999 keeps, 5:00 resets)
  - classifyObserverReturn and ObserverReturnKind (brief / interrupted / acquisitionActive / genuine)
  - AstrContextNotifier.resetToCurrentSelection (resets place AND time, automatic origin, no duplicate fix)
  - ObserverInterruptionLease API (beginInterruption, holdInterruption, permissionPromptChanged, hasActiveInterruption)
  - showObserverPickerSheet wrapping the shell date picker and both location-picker entry points
affects: [10-05, 10-07, 10-12]
actuals:
  tokens: 20063
  tasks: 2
  commits: 6
plan_head_before: c88c6c9f1180fc6d2434505af7d224880a732709
plan_head_after: 1072712399f9f8cba231c6dd0474a6e396d2f079
tech-stack:
  added: []
  patterns:
    - Clock-injected lifecycle classification (observerClockProvider), no wall-clock sleeps
    - Scoped interruption leases released in finally, idempotent, nested, released on owner/content dispose
    - Interval marking - a lease open at leave, opened while away or open at resume marks the whole interval
key-files:
  created:
    - lib/features/context/presentation/providers/observer_lifecycle_provider.dart
    - test/features/context/observer_lifecycle_test.dart
    - website/content/source/lib/features/context/presentation/providers/observer_lifecycle_provider.dart
    - website/content/source/lib/core/services/location_service_provider.dart
  modified:
    - lib/features/context/presentation/providers/astr_context_provider.dart
    - lib/my_app.dart
    - lib/app/router/scaffold_with_nav_bar.dart
    - lib/core/services/location_service_provider.dart
    - test/features/context/astr_context_test.dart
    - docs/runtime-contracts.md
    - website/content/offline.mdx
    - website/content/source/manifest.json
    - website/content/source/lib/app/router/scaffold_with_nav_bar.dart
    - website/content/source/lib/my_app.dart
    - website/content/source/lib/features/context/presentation/providers/astr_context_provider.dart
    - website/src/lib/source.ts
key-decisions:
  - "One lifecycle owner: MyApp forwards every AppLifecycleState to ObserverLifecycleController; hidden/paused open one away interval, inactive alone and a stray resumed never create a return."
  - "Five-minute threshold with equality resetting; a genuine return calls resetToCurrentSelection, which resets place and time with an automatic origin (cannot clear a durable GPS Ignore) and never restarts a running acquisition."
  - "Interruptions are leases owned by the controller, not screen flags. An interval is interrupted if a lease was open when it began, opened during it, or is still open at resumed, so a permission prompt answered just before Flutter reports the return still counts."
  - "Pickers are leased at the caller (showObserverPickerSheet) rather than inside NightPickerSheet/LocationSheet; nested sheets (location options) sit inside the outer lease. The lease releases in finally and again on content dispose."
  - "The add-location search is a navigated screen, not a lease: its route can outlive any awaited future, so leasing it could leave a stuck exemption."
  - "The OS permission prompt is leased through locationServiceProvider passing permissionPromptChanged as DeviceLocationService.onPermissionPromptChanged; an unbalanced close is ignored."
patterns-established:
  - "Later reminder/startup flows read observerLifecycleProvider.hasActiveInterruption to defer instead of interrupting an open prompt or picker."
  - "Any new modal picker that edits the shared observer selection opens through showObserverPickerSheet (or holdInterruption)."
requirements-completed: [DOC-01, DOC-02, RUN-01]
coverage:
  - id: D1
    description: D-01 boundary - 4:59.999 keeps manual place/date, 5:00 and 5:00.001 reset both place and time; hidden/paused duplicates count one interval; missing notifications never invent a return; one interval resets at most once; an active acquisition is not restarted; automatic origin preserved; a failed reset keeps the previous selection identified.
    requirement: RUN-01
    verification:
      - kind: unit
        ref: "test/features/context/observer_lifecycle_test.dart#D-01 genuine return boundary"
        status: pass
      - kind: unit
        ref: "test/features/context/astr_context_test.dart#resetToCurrentSelection"
        status: pass
    human_judgment: false
  - id: D2
    description: Current-time mode advances to the clock on return without a new generation; manual time stays fixed through ticks and brief returns.
    requirement: RUN-01
    verification:
      - kind: unit
        ref: "test/features/context/observer_lifecycle_test.dart#current and manual time in the foreground"
        status: pass
    human_judgment: false
  - id: D3
    description: Interruption leases - picker and permission prompt held beyond five minutes preserve the selection; leases released while away or opened while away mark the interval; nesting, double release, success/null/async and sync exceptions and owner disposal all release; the next uninterrupted return resets exactly once.
    requirement: RUN-01
    verification:
      - kind: unit
        ref: "test/features/context/observer_lifecycle_test.dart#D-01/D-02 interruption leases"
        status: pass
      - kind: integration
        ref: "test/features/context/observer_lifecycle_test.dart#OS permission prompt through the production location service"
        status: pass
    human_judgment: false
  - id: D4
    description: Real entry points - the shell's date picker (NightPickerSheet) and location picker (LocationSheet) hold leases; the date picker held 11 minutes keeps the manual selection and closing it is not a fix attempt; a torn-down picker releases its lease.
    requirement: RUN-01
    verification:
      - kind: automated_ui
        ref: "test/features/context/observer_lifecycle_test.dart#real picker entry points"
        status: pass
      - kind: automated_ui
        ref: test/features/context/presentation/widgets/location_sheet_test.dart
        status: pass
    human_judgment: false
  - id: D5
    description: Runtime contract and offline page document the threshold, duplicate/missing signals, current/manual time, interruption leases and the add-location exception, with registered source excerpts of the actual APIs.
    requirement: DOC-02
    verification:
      - kind: other
        ref: "isolated /tmp/astr10-04-index/website (index export): tsc, lint, build (webpack), build:turbo, check, check --http prod (/tmp/10-04-idx-*.log)"
        status: pass
    human_judgment: false
  - id: D6
    description: Device/simulator behaviour of the OS permission prompt, date/location pickers, a short app switch and a genuine five-minute return.
    requirement: RUN-01
    verification: []
    human_judgment: true
    rationale: The plan's human-check (simulator permission prompt, pickers, short switch, genuine return) was not run; only controlled-clock and widget tests ran. Phase 20 physical-device qualification remains open.
duration: 2h 42m (wall clock, including a provider quota outage between sessions)
completed: 2026-11-01
---

# Phase 10 Plan 04: Five-minute genuine return with interruption leases Summary

**One lifecycle owner (ObserverLifecycleController) resets the shared place and time only after an uninterrupted absence of five minutes or more, and explicit leases exempt the OS permission prompt and the shell's date/location pickers however long they stay open.**

## Performance

- **Duration:** 2h 42m wall clock (19:19 to 22:02 IST), including an interrupted session (provider 429) between Task 2 RED and GREEN
- **Started:** 2026-11-01T13:49:25Z
- **Completed:** 2026-11-01T16:32:00Z
- **Tasks:** 2
- **Files modified:** 16 (plan range c88c6c9..1072712)

## Accomplishments

- `kResumeReacquireThreshold` is five minutes with equality resetting. `classifyObserverReturn` is the single decision rule: below the threshold is `brief`, an overlapping interruption is `interrupted`, a running acquisition is `acquisitionActive`, otherwise `genuine`.
- `MyApp` forwards every lifecycle state to the controller instead of classifying them itself. `hidden`/`paused` duplicates open one interval, and `inactive` alone or a stray `resumed` never invents a return.
- `resetToCurrentSelection` resets place and time on a genuine return. It keeps the automatic origin so it cannot clear a durable GPS Ignore, and it never starts a second fix.
- Interruption leases: `beginInterruption`, `holdInterruption` (releases in `finally`), `permissionPromptChanged` (the 10-02 `DeviceLocationService` hook, wired in `locationServiceProvider`) and `hasActiveInterruption`. Leases nest, double release is harmless, and disposing the owner releases every lease.
- `showObserverPickerSheet` wraps the top-bar date picker, the top-bar location picker and the recovery "Choose location" action. It releases on completion and on content disposal, so a torn-down route cannot leave a stuck exemption.
- `docs/runtime-contracts.md` and `website/content/offline.mdx` describe the threshold, signals, time modes and leases. The offline page excerpts the real `observer_lifecycle_provider.dart` and `location_service_provider.dart`, both now registered and mirrored.

## Public signatures (for reminder/startup consumers)

```dart
const Duration kResumeReacquireThreshold = Duration(minutes: 5);
enum ObserverInterruptionKind { permissionPrompt, picker, system }
enum ObserverReturnKind { brief, interrupted, acquisitionActive, genuine }
ObserverReturnKind classifyObserverReturn({required Duration awayFor, required bool interrupted, required bool acquiringNow});
class ObserverInterruptionLease { ObserverInterruptionKind kind; bool get isActive; void release(); }
class ObserverLifecycleController {
  bool get isAway; bool get hasActiveInterruption;
  ObserverReturnKind? didChangeAppLifecycleState(AppLifecycleState state);
  ObserverInterruptionLease beginInterruption(ObserverInterruptionKind kind);
  Future<T> holdInterruption<T>(ObserverInterruptionKind kind, Future<T> Function() body);
  void permissionPromptChanged({required bool active});
  void dispose();
}
final Provider<ObserverLifecycleController> observerLifecycleProvider;
Future<T?> showObserverPickerSheet<T>({required BuildContext context, required WidgetRef ref, required WidgetBuilder builder});
// AstrContextNotifier
Future<void> resetToCurrentSelection();
```

## Task Commits

1. **Task 1: Classify returns and reset both place and time only when eligible**
   - `d3d0672` test: failing five-minute genuine-return lifecycle tests (RED)
   - `051a513` feat: reset place and time only on a genuine five-minute return (GREEN; MyApp wiring and runtime-contracts)
   - `012f2a9` docs: offline page and byte-identical mirrors of `my_app.dart` and `astr_context_provider.dart`
2. **Task 2: Wire permission and picker exemptions across real entry points**
   - `1f998a7` test: failing permission and picker interruption tests (RED)
   - `c936443` feat: interruption leases across the permission prompt and pickers (GREEN)
   - `1072712` docs: runtime-contracts and offline page for leases, manifest registration and mirrors

No REFACTOR commits. Plan metadata commit intentionally skipped (`skipped_commit_docs_false`): `commit_docs=false`, and `.planning` is never staged.

## TDD Gate Compliance

- **Task 1 RED** (`d3d0672`): `10-04-lifecycle-red-evidence.json` returns **RED_EVIDENCE_OK** (`target_test_failed`). Target: "Genuine return at exactly five minutes resets manual time and place". Semantic assessment: the target ran and failed on its planned `isCurrentTime` assertion (expected true, actual false). The old reset path re-acquired the place but kept the manual 2028 date. The siblings failed on their planned classification assertions under the old 30-second threshold. There were no load, compile or fixture faults.
- **Task 2 RED** (`1f998a7`): `10-04-interruption-red-evidence.json` returns **RED_EVIDENCE_OK** (`target_test_failed`, 3 tests, 3 failing). Target: "The date picker held beyond five minutes keeps the manual selection". Semantic assessment: the test pumped the real `ScaffoldWithNavBar`, tapped the real date control and found `NightPickerSheet`. It then failed on the planned classification (interrupted expected, genuine actual). The siblings failed on their planned assertions: a released-while-away lease did not mark the interval, and the production location service had no prompt hook. There were no load or fixture faults.
- GREEN commits `051a513` and `c936443` follow their RED commits.

## Verification

- **Focused Flutter (Task 2 verify plus Task 1 files):** `flutter test test/features/context/observer_lifecycle_test.dart test/features/context/presentation/widgets/location_sheet_test.dart test/features/context/astr_context_test.dart`: 45 passed, 0 failed.
- **Full Flutter suite:** `flutter test`: 940 passed, 12 skipped, 0 failed (the 12 skips were already in the suite and are not from 10-04).
- **Analysis:** `flutter analyze` on the five changed Dart files reports no issues. `flutter analyze lib test` reports 0 errors; the remaining warnings and infos were already in untouched files.
- **Website, committed state:** the index was exported to `/tmp/astr10-04-index` (`git checkout-index`, `node_modules` cloned, ignored Satoshi fonts copied). In order: `npx --no-install tsc --noEmit` 0, `npm run lint` 0, `npm run build` (webpack) 0, `npm run build:turbo` 0, `npm run check` 0 (59 source copies match), `npm run check -- --http prod` 0 (all pages 200, headless Chrome console clean, server log clean). The prod HTTP check served a webpack rebuild done after the turbo build. Logs: `/tmp/10-04-idx-*.log`. Port 3107 was used and is now closed. The owner's server on 3000 was not touched.
- **Website, real tree static check:** `node scripts/check-docs.mjs` in `website/` returned 0 (`/tmp/10-04-root-check.log`), including the tracked-font guard that the git-less copy skips.
- **Mirrors:** the registered copies of `observer_lifecycle_provider.dart`, `location_service_provider.dart` and `scaffold_with_nav_bar.dart` are byte-identical to the originals. `git diff --check c88c6c9..HEAD` passes.
- **Not run:** the plan's human-check (simulator permission prompt, date/location picker, short switch and genuine return). It is logged in `.planning/WINDOWS.md` as `unrun-verify`.

## Decisions Made

See `key-decisions` in the frontmatter. In short: one lifecycle owner, a five-minute threshold where equality resets, and leases owned by the controller and applied at the callers. The add-location screen is deliberately not leased.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking / ledger extension] Permission prompt entry point lives in `locationServiceProvider`**
- **Found during:** Task 2
- **Issue:** The real OS prompt is reached only through `DeviceLocationService`, which `lib/core/services/location_service_provider.dart` builds. That file was not in the plan's ledger. Without wiring it, the 10-02 hook stayed null and the prompt held no lease.
- **Fix:** The provider passes `observerLifecycleProvider.permissionPromptChanged` as `onPermissionPromptChanged`. The ledger was extended with this file and its registered mirror, preserving D-21 parity.
- **Verification:** "OS permission prompt through the production location service" tests (hook balance and a 7-minute prompt that keeps the selection).
- **Committed in:** `c936443`, `1072712`

**2. [Owner prerequisite] One-line Dart excerpt pattern in `website/src/lib/source.ts`**
- **Found during:** Task 2 website build in the isolated index copy
- **Issue:** At HEAD the Dart declaration pattern does not match generic functions, so `showObserverPickerSheet<T>(` failed prerender (`Symbol "showObserverPickerSheet" not found`).
- **Fix:** The owner's existing uncommitted one-line hunk, dated 2026-10-13, accepts `<...>` type parameters. It is the file's only diff, and it was staged unchanged as the minimal prerequisite (10-01/10-03 precedent).
- **Committed in:** `1072712`

### Scope notes

- `lib/app/router/night_picker_sheet.dart` and `lib/features/context/presentation/widgets/location_sheet.dart` are unchanged. The lease is taken at the caller (`showObserverPickerSheet`), so the sheets need no change. The nested `showLocationOptions` sheet sits inside the outer location-sheet lease.
- **Not staged:** the owner's manifest hunk (removed graph/card entries and the `night_picker_sheet.dart` registration) and the untracked `website/content/source/lib/app/router/night_picker_sheet.dart` mirror. As 10-03 recorded, both belong to the owner's `sheet.mdx` work. Only the two 10-04 manifest lines were staged, via `git apply --cached`.
- Task 1 GREEN (`051a513`) removed the old `shouldReacquireOnResume` 30-second "resume policy" tests from `astr_context_test.dart`. The `classifyObserverReturn` boundary tests and the new `resetToCurrentSelection` tests replace them.

---

**Total deviations:** 1 auto-fixed (Rule 3) and 1 owner prerequisite staged, plus scope notes. **Impact:** both changes were needed to wire and document the real entry points. Nothing outside lifecycle/interruption scope was added.

## Issues Encountered

The first executor stopped on a provider quota error (429) after Task 2 RED. The uncommitted Task 2 GREEN work was complete in the working tree. This continuation verified it, committed only the 10-04 hunks and ran the website sequence on an export of the committed index.

## Known Stubs

None.

## Threat Flags

None. T-10-07 (lease ownership, threshold boundaries, generation-guarded reset) and T-10-08 (finally/dispose release, nested-lease and subsequent-return tests) are mitigated as planned. No new network, auth or storage surface was added.

## User Setup Required

None.

## Next Phase Readiness

- 10-05 (GPS reminder policy) can defer through `observerLifecycleProvider.hasActiveInterruption` and should open any new prompt through `holdInterruption`.
- Device lifecycle behaviour is still unverified on real hardware (Phase 20).

---
*Phase: 10-current-baseline-and-runtime-consistency*
*Completed: 2026-11-01*

## Self-Check: PASSED

- Files: observer_lifecycle_provider.dart, observer_lifecycle_test.dart and both new source mirrors exist.
- Commits: d3d0672, 051a513, 012f2a9, 1f998a7, c936443 and 1072712 are all ancestors of HEAD; measured `git rev-list --count c88c6c9..HEAD` = 6.
- SUMMARY commit: skipped_commit_docs_false (intentional).
