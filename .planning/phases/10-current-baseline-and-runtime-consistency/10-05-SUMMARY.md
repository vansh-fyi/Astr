---
phase: 10-current-baseline-and-runtime-consistency
plan: "05"
subsystem: runtime
tags: [flutter, riverpod, get_storage, geolocator, dialog, gps, reminder, lifecycle]
status: complete
requires:
  - phase: 10-02
    provides: LocationServicesDisabledFailure through the shared acquisition, LocationAttemptOrigin (automatic / explicitCurrent), ObserverAcquisitionState
  - phase: 10-03
    provides: showAstrDialogResult / AstrDialogResult (primary, secondary, dismissed), per-navigator dialog turns, fallbackFocus
  - phase: 10-04
    provides: ObserverLifecycleController (single lifecycle owner, isAway, hasActiveInterruption leases)
provides:
  - GpsReminderSuppression (versioned value, compatibility reader), GpsReminderStore interface, StoredGpsReminder (GetStorage, key gps_reminder_v1)
  - GpsReminderController / gpsReminderProvider with kGpsReminderInterval (10 min) and kGpsReminderDeferRetry (1 s)
  - GpsReminderPresenter interface; gpsReminderStoreProvider and locationServicesEnabledProvider overrides
  - GpsRecoveryHost mounted once in ScaffoldWithNavBar
  - explicitCurrentAttempt() as the only Ignore-clear command, issued by AstrContextNotifier for explicitCurrent attempts
  - MyApp feeds setForeground(!isAway) from the shared lifecycle owner
affects: [10-07, 10-12, startup route, location recovery, Phase 20 device qualification]
actuals:
  tokens: 24974
  tasks: 2
  commits: 6
plan_head_before: 10c717982fa4120249248d7535f6b75513600c55
plan_head_after: d8a6d61268e8d7d3b0943d5dcf6eea4aafa5f108
tech-stack:
  added: []
  patterns:
    - "Policy controller with injected clock, probe, interruption check and timer factory; the widget host is only a presenter"
    - "One pending reminder plus one due instant and an ownership token, instead of a queue or background job"
    - "Async store reads that await GetStorage.initStorage, so an early read cannot miss a stored choice"
key-files:
  created:
    - lib/features/context/data/gps_reminder_store.dart
    - lib/features/context/presentation/providers/gps_reminder_provider.dart
    - lib/features/context/presentation/widgets/gps_recovery_host.dart
    - test/features/context/gps_reminder_test.dart
    - test/features/context/presentation/widgets/gps_recovery_host_test.dart
    - website/content/source/lib/features/context/data/gps_reminder_store.dart
    - website/content/source/lib/features/context/presentation/providers/gps_reminder_provider.dart
    - website/content/source/lib/features/context/presentation/widgets/gps_recovery_host.dart
  modified:
    - lib/features/context/presentation/providers/astr_context_provider.dart
    - lib/app/router/scaffold_with_nav_bar.dart
    - lib/my_app.dart
    - docs/runtime-contracts.md
    - docs/phase-10-reconciliation.md
    - website/content/components/dialog.mdx
    - website/content/offline.mdx
    - website/content/source/manifest.json
    - website/content/source/lib/app/router/scaffold_with_nav_bar.dart
    - website/content/source/lib/my_app.dart
    - website/content/source/lib/features/context/presentation/providers/astr_context_provider.dart
key-decisions:
  - "Only LocationServicesDisabledFailure arms the reminder. Services are probed again (locationServicesEnabledProvider) before every prompt; on, the reminder disarms until a new disabled-services failure. A failed probe shows nothing and retries after ten minutes."
  - "Understood and dismissal both set one due instant ten minutes ahead (equality eligible). Dismissal writes nothing. Ignore is durable and clears the pending reminder."
  - "Only Ignore is persisted (GpsReminderSuppression {version, ignored, changedAt} under gps_reminder_v1). Reminder timing is session state, so a cold start with services off may prompt again unless Ignore is stored."
  - "The clear command is called directly by AstrContextNotifier._acquire for explicitCurrent origins, guarded by ref.exists(gpsReminderProvider). MyApp reads the provider in initState so it always exists in the app; existing tests that never create it are unaffected."
  - "An explicit attempt clears Ignore but keeps any due instant, so retrying inside ten minutes of Understood does not re-prompt early; the location sheet's local status already explains the cause."
  - "The host presents only while ModalRoute.isCurrentOf(shell) is true, so root sheets, dialogs and pushed screens defer it and closing them triggers the recheck through didChangeDependencies. Leases (permission prompt, pickers) defer through hasActiveInterruption with a one-second foreground retry."
  - "Leaving during a probe invalidates it; an open dialog survives a brief absence and its answer counts. A detached or disposed host drops any late result."
  - "Automatic reminders return focus to the host's 'Location recovery' region. The shared helper restores to the route's focus scope when no control had focus, so the host requests its region in a later post-frame callback instead of changing the shared dialog."
patterns-established:
  - "Durable user choices are written, never deleted, and a failed write is reported (persistenceLimited) rather than claimed as durable."
  - "Feature flows that must not stack modals implement a presenter and gate on route currency plus interruption leases."
requirements-completed: [DOC-01, DOC-02, RUN-01]
coverage:
  - id: D1
    description: "D-05 eligibility: only disabled services arm; one dialog per condition; fresh service check before prompting; 9:59.999 waits and 10:00 reminds after Understood; dismissal is not Ignore and waits ten minutes; services on ends eligibility; missed periods coalesce to one on return; deferral behind an interruption or modal with recheck; stale probe and detached host never publish"
    requirement: RUN-01
    verification:
      - kind: unit
        ref: "test/features/context/gps_reminder_test.dart#D-05 eligibility"
        status: pass
    human_judgment: false
  - id: D2
    description: "D-06 durable Ignore: versioned store round trip and malformed values rejected; Ignore survives a reconstructed controller and store; automatic acquisition and genuine-return resets keep it; an explicit current-location attempt through AstrContextNotifier clears it by writing; failed write keeps it in memory with persistenceLimited; unreadable store is a limitation"
    requirement: RUN-01
    verification:
      - kind: unit
        ref: "test/features/context/gps_reminder_test.dart#durable suppression store, D-06 durable Ignore"
        status: pass
    human_judgment: false
  - id: D3
    description: "GpsRecoveryHost: one shared dialog with the exact title/body and Ignore before Understood; denial, timeout and zone outage show none; Ignore across restart until an explicit attempt; Understood ten-minute reminder; backdrop and back dismiss without Ignore; deferral behind an open sheet with recheck; focus returns to the trigger or the recovery region; manual search reachable; the shell mounts the host; no background registration in the sources"
    requirement: RUN-01
    verification:
      - kind: automated_ui
        ref: "test/features/context/presentation/widgets/gps_recovery_host_test.dart (9 tests)"
        status: pass
      - kind: automated_ui
        ref: "test/core/design/astr_feedback_test.dart"
        status: pass
      - kind: other
        ref: "flutter test (full suite): 981 passed, 12 skipped (/tmp/10-05-full-suite.log)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Runtime contract, offline and dialog pages document the policy; three new sources registered and synced with the re-synced scaffold, my_app and astr_context_provider mirrors; six ordered website checks on the committed index"
    requirement: DOC-02
    verification:
      - kind: other
        ref: "isolated /tmp/astr10-05-index/website: tsc, lint, build (webpack), build:turbo, check, check --http prod (/tmp/10-05-idx-*.log); root static check /tmp/10-05-root-check.log"
        status: pass
    human_judgment: false
  - id: D5
    description: "Visual adequacy of the shell with the GPS-off dialog at desktop, narrow, 200% text on a short screen and Red Mode"
    requirement: DOC-01
    verification:
      - kind: automated_ui
        ref: "/tmp/10-05-flutter-shell-gps-{desktop,narrow,text200-short,narrow-red}.png (.planning/.../10-05-visual_test.dart)"
        status: pass
    human_judgment: true
    rationale: "Widget-harness renders with real fonts. Icon glyphs are placeholders because the harness loads no icon font. Not a device or live Red Mode review."
  - id: D6
    description: "Simulator/device GPS-off, Ignore, Understood, dismissal, enabling services in settings, overdue return, and MyApp's foreground forwarding on a real lifecycle"
    requirement: RUN-01
    verification: []
    human_judgment: true
    rationale: "The plan's human-check was not run. MyApp's setForeground(!isAway) wiring is covered by reading and analysis only. Phase 20 device qualification remains open."
duration: 16 min
completed: 2026-11-02
---

# Phase 10 Plan 05: GPS-off reminder Summary

**A durable Ignore for the GPS-off dialog (versioned `gps_reminder_v1`, cleared only by an explicit current-location attempt), a ten-minute foreground reminder that checks location services again first and never stacks, and a single `GpsRecoveryHost` in the shell that presents the shared dialog with Ignore then Understood.**

## Performance

- **Duration:** 16 min, measured from the recorded plan start. It does not include the time spent reading context before that.
- **Started:** 2026-11-01T19:29:46Z
- **Completed:** 2026-11-01T19:45:26Z
- **Tasks:** 2 (TDD, RED then GREEN each)
- **Files modified:** 19 (outside `.planning`)

## Accomplishments

- `GpsReminderController` enforces D-04 to D-06:
  - only disabled location services arm it;
  - it keeps one due instant and one ownership token;
  - it probes the services before every prompt;
  - it waits ten minutes after Understood or a dismissal;
  - Ignore is durable;
  - nothing runs in the background.
- `GpsReminderStore` / `StoredGpsReminder` persist a versioned, validated choice. A failed write keeps Ignore for the session and reports `persistenceLimited`.
- `AstrContextNotifier` issues the only clear command at the start of an `explicitCurrent` attempt. Automatic attempts and genuine-return resets never clear Ignore.
- `GpsRecoveryHost` is mounted once in `ScaffoldWithNavBar`:
  - it presents `showAstrDialogResult` with the location sheet's disabled-services copy;
  - it defers behind any route, sheet, dialog or interruption lease;
  - it restores focus to the trigger or to the recovery region.
- `MyApp` keeps the policy alive and feeds `setForeground(!isAway)` from the shared lifecycle owner. There is no second observer.
- Documentation and mirrors:
  - `runtime-contracts.md`, the offline page and the dialog page document the policy;
  - the offline page has source excerpts of the three new files;
  - the manifest registers the three new files and the changed mirrors are synced;
  - the phase ledger records the evidence.

## Task Commits

1. **Task 1: durable suppression and foreground reminder eligibility**
   - RED `e2d6ca9` test(10-05): add failing GPS-off reminder policy tests
   - GREEN `6da74f8` feat(10-05): durable GPS-off Ignore and foreground reminder policy (includes the runtime-contracts update)
2. **Task 2: single recovery host and explicit retry controls**
   - RED `2a3d431` test(10-05): add failing GPS recovery host tests
   - GREEN, app `c67716d` feat(10-05): mount the GPS recovery host in the shell
   - Website `9e523ae` docs(10-05): document the GPS-off reminder and mirror its sources
   - Ledger `d8a6d61` docs(10-05): record GPS-off reminder evidence in the phase ledger

**Plan metadata:** skipped (commit_docs false; `.planning` is never staged).

## TDD Gate Compliance

| Task | RED | GREEN | RED evidence |
|------|-----|-------|--------------|
| 1 | `e2d6ca9` | `6da74f8` | `10-05-reminder-red-evidence.json`: RED_EVIDENCE_OK |
| 2 | `2a3d431` | `c67716d` | `10-05-host-red-evidence.json`: RED_EVIDENCE_OK |

- **Task 1 RED.** The target "Understood allows exactly one reminder at ten minutes while GPS stays off" failed on its planned `dueAt` assertion: expected now plus ten minutes, got null. The two sibling targets failed on their planned assertions: the restarted controller was not ignored, and the stored Ignore stayed true after an explicit attempt. The RED seam compiled with the final API. There was no load, compile or fixture failure.
- **Task 2 RED.** The target failed on `find.byType(AstrDialog)`, which found 0. The shell target failed on `find.byType(GpsRecoveryHost)`, which also found 0. The seam host only mounted its child.
- **REFACTOR.** None needed.

## Files Created/Modified

- `lib/features/context/data/gps_reminder_store.dart`: `kGpsReminderStorageKey`, `GpsReminderSuppression`, `GpsReminderStore`, `StoredGpsReminder`.
- `lib/features/context/presentation/providers/gps_reminder_provider.dart`: `kGpsReminderInterval`, `kGpsReminderDeferRetry`, `GpsReminderPresenter`, `GpsReminderController`, `gpsReminderStoreProvider`, `locationServicesEnabledProvider`, `gpsReminderProvider`.
- `lib/features/context/presentation/widgets/gps_recovery_host.dart`: `GpsRecoveryHost`, with the focus region labelled "Location recovery".
- `lib/features/context/presentation/providers/astr_context_provider.dart`: the explicit-attempt clear command.
- `lib/app/router/scaffold_with_nav_bar.dart`: the host wraps the shell body.
- `lib/my_app.dart`: keeps the controller alive and forwards the foreground state.
- Tests: `test/features/context/gps_reminder_test.dart` (18) and `test/features/context/presentation/widgets/gps_recovery_host_test.dart` (9).
- Docs: `docs/runtime-contracts.md` (the complete policy) and `docs/phase-10-reconciliation.md` (the 10-05 evidence).
- Website:
  - `content/components/dialog.mdx`: prose and the token "app uses today" column;
  - `content/offline.mdx`: prose and three excerpts;
  - `content/source/manifest.json`: three lines;
  - six synced copies.

## Decisions Made

See key-decisions in the frontmatter. Most notably:

- Only Ignore is persisted.
- The clear command is a direct call from the shared acquisition, not a heuristic on resumed events.
- The host gates on the shell route being current, plus interruption leases.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] An automatic reminder returned focus to the route scope, not the recovery region**
- **Found during:** Task 2 GREEN (focus test)
- **Issue:** When no control had focus, `showAstrDialogResult` recorded the route's `FocusScopeNode` as the previous focus. It restored that node and never used `fallbackFocus`.
- **Fix:** The host detects the automatic case (primary focus is null or a scope) and requests its "Location recovery" region in a later post-frame callback. The shared dialog component is unchanged, so no canonical or mirror change was needed.
- **Files modified:** `lib/features/context/presentation/widgets/gps_recovery_host.dart`
- **Verification:** "focus returns to the trigger, else to the recovery region"
- **Committed in:** `c67716d`

**2. [Rule 2 - Missing critical] An early GetStorage read could miss a stored Ignore**
- **Found during:** Task 1 design
- **Issue:** `main()` never awaits `GetStorage.init`, so a synchronous read at startup can run before the box loads and silently drop a durable Ignore. That would break D-06.
- **Fix:** `GpsReminderStore.read` and `write` are async and await `storage.initStorage`. The controller awaits `ready` before every decision, and a choice made before the load completes wins over the stored value.
- **Committed in:** `e2d6ca9` (store) and `6da74f8` (controller)

### Scope notes

- **Ledger extension:** `docs/phase-10-reconciliation.md` gained a 10-05 section. The plan names an "evidence ledger" but does not list the file. It was a separate root commit (`d8a6d61`).
- **Unchanged ledger file:** `lib/features/context/presentation/widgets/location_sheet.dart` is listed in the plan but unchanged. Its current-location row already calls `refreshLocation(origin: explicitCurrent)`, which now clears Ignore through `AstrContextNotifier`. The host reuses its `locationRecoveryTitle` and `locationRecoveryDetail` copy. Its mirror is unchanged.
- **Not edited:** the owner-untracked `website/src/components/app/component-playgrounds.tsx`. Its dialog "GPS guidance" usage already matches the host's labels and outcome API.
- **Owner hunks left unstaged:** in `website/content/source/manifest.json`, only the three 10-05 lines were staged, through `git apply --cached`. The owner's removed graph/card entries and the `night_picker_sheet.dart` registration stay in the working tree.
- **File-level lint ignore:** both new test files carry `// ignore_for_file: cascade_invocations`. Each statement is one event in a timeline.

---

**Total deviations:** 2 auto-fixed (1 Rule 1, 1 Rule 2), plus scope notes. **Impact:** both were needed for the S2 focus rule and the D-06 durability rule. There is no new dependency and no change to the shared dialog component.

## Issues Encountered

- The widget-harness captures draw Ionicons as placeholder squares because the icon font is not loaded. Layout and text are real.
- One read-only `git stash list` was run by mistake, piped into an invalid `head -0`, so it printed nothing. No stash entry was created, applied or dropped.

## Verification

- **Focused tests:** `flutter test test/features/context/gps_reminder_test.dart test/features/context/presentation/widgets/gps_recovery_host_test.dart test/core/design/astr_feedback_test.dart` passed, 60 tests (`/tmp/10-05-t2-verify.log` in the scratchpad).
- **Wider set:** context, core, navigation, dashboard and profile passed, 819 tests.
- **Full suite:** 981 passed, 12 skipped, 0 failed (`/tmp/10-05-full-suite.log`).
- **Analysis of the eight changed or new Dart files:** no errors or warnings. Three pre-existing infos remain in `astr_context_provider.dart`, and none were introduced.
- **Website:** the six ordered checks passed on the committed index in `/tmp/astr10-05-index/website` (`/tmp/10-05-idx-{tsc,lint,webpack,turbo,check,http}.log`). The root static check on the working tree passed. The owner's dev server on port 3000 was not touched.
- **Source parity:** `sync-source --check` reports 63 copies matching the repository in the working tree. The index export reports 62 matching, with 9 originals absent because the owner deleted them.
- **Not run:**
  - the simulator or device human-check: GPS off, Ignore, Understood, dismissal, enabling services in settings and an overdue return;
  - a web visual review of the changed prose pages (prose only, no component change);
  - a live Red Mode review.

## User Setup Required

None. No external service configuration is required.

## Next Phase Readiness

- 10-07 can adopt the startup route knowing that GPS-off recovery is handled by the shell host. The startup surface does not need its own GPS dialog.
- Open: device and simulator evidence for D-04 to D-06, which is Phase 20 / WINDOWS.

---
*Phase: 10-current-baseline-and-runtime-consistency*
*Completed: 2026-11-02*

## Self-Check: PASSED
