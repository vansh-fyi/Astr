---
phase: 15-catalogue-artifacts-and-owned-caches
plan: "05"
subsystem: catalogue
tags: [catalogue, installer, candidate-confirm, rollback, crash-recovery, low-disk, method-channel, packs]

requires:
  - phase: 15-catalogue-artifacts-and-owned-caches
    provides: plan 01 release format, hash-streaming staged installer, atomic active pointer, bounded block reader and the production repository and lookup providers
provides:
  - Active pointer with active, previous and candidate slots; a candidate is never served until its core opens
  - Free-space preflight (typed lowDisk and spaceUnknown refusals) over an astr/catalogue_storage MethodChannel with Android StatFs and iOS volume-capacity handlers
  - Resumable staging named for the exact manifest, reconciling a partial file against its verified prefix
  - Reader leases so pruning never deletes a release under a read; stale serving with the prior release's own provenance when a candidate cannot open
  - Recovery pass, rollback in both modes, optional pack install and removal, pack carry-over across upgrades
  - A host Dart child process that is SIGKILLed at each of 11 persisted seams (plus pack install and removal) with a fresh process reopening and a third finishing the install
affects: [15-06, 15-07, phase-18-search, phase-20-device-qualification]

plan_head_before: 51bab2731acbf18bca2a26f415076055ac532720
plan_head_after: 02a2a2c1246642282c63c410239e26d238c20fd4

actuals:
  tokens: 45000
  tasks: 2
  commits: 3

tech-stack:
  added: []
  patterns:
    - "Three-slot pointer (active, previous, candidate) replaced whole by a flushed same-directory temp rename; confirmation and pruning are separate writes"
    - "Staging directory named release.manifest-hash.pack-choice so resume is only ever for the same exact candidate"
    - "Stage hooks awaited after each persisted seam, so a child killed inside a hook leaves exactly that state on disk"
    - "Reader leases (in-process pins) gate pruning and pack removal"
    - "Plain-Dart disk-space interface in the data layer; the MethodChannel implementation lives in the provider file so a host Dart child can import the installer"

key-files:
  created:
    - lib/features/catalog/data/artifacts/catalogue_disk_space.dart
    - test/features/catalog/data/artifacts/catalogue_crash_worker.dart
  modified:
    - lib/features/catalog/data/artifacts/catalogue_installer.dart
    - lib/features/catalog/data/artifacts/catalogue_release_reader.dart
    - lib/features/catalog/presentation/providers/catalogue_artifacts_provider.dart
    - test/features/catalog/data/artifacts/catalogue_release_test.dart
    - android/app/src/main/kotlin/com/astr/app/MainActivity.kt
    - ios/Runner/AppDelegate.swift
    - docs/runtime-contracts.md
    - docs/catalogue-pack-format.md

key-decisions:
  - "A fresh install is a candidate. A read (or install with confirmNow) opens its core; only then does it become active, so the prior release serves, whole on disk, until the new core has opened (D-08)"
  - "Confirmation and pruning are separate pointer writes: confirmed records the new active and the previous; the previous leaves the pointer first and its directory is deleted after, so a kill between leaves an orphan that recovery removes"
  - "Rollback mode 1 switches to the previous release while it exists and opens; mode 2 stages an older verified release from a source and activates it only after its core opens. With D-08 pruning, mode 1 is reachable only with retainPrevious or a pinned reader"
  - "Unknown free space is a typed refusal, never a guess; the app-support volume answers through one channel on both platforms"
  - "Pack directories are renamed into their release whole, dependencies first, so a kill leaves only packs whose own dependencies are present"
  - "Pins are in-process only; two processes sharing a root are not supported and the docs say so"

requirements-completed: ["CAT-05"]

coverage:
  - id: D1
    description: "An upgrade from release A to B goes through a candidate: A serves, whole on disk, until B's core opens; a pack-only id and alias resolve through the production repository and lookup on both sides of activation, with a release-pinned cursor and bounded index reads across a reopen"
    requirement: "CAT-05"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/artifacts#upgrades A to B: the prior release serves, with its bytes, until B opens"
        status: pass
    human_judgment: false
  - id: D2
    description: "A candidate that cannot open leaves the prior release serving as stale with its own provenance, and nothing is deleted"
    requirement: "CAT-05"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/artifacts#a candidate that cannot open leaves the prior release serving, stale, with its own provenance"
        status: pass
    human_judgment: false
  - id: D3
    description: "Free-space preflight, unknown space, a full volume mid-write, an over-long stream and a resumed interrupted download are typed, delete no known-good release and resume only the same exact candidate"
    requirement: "CAT-05"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/artifacts#device upgrade through a bounded candidate (D-06, D-08)"
        status: pass
    human_judgment: false
  - id: D4
    description: "The astr/catalogue_storage channel answers known, unknown, error and missing-plugin cases and is the production default"
    requirement: "CAT-05"
    verification:
      - kind: unit
        ref: "flutter test --no-pub test/features/catalog/data/artifacts#a native free-space channel answers known, unknown and missing-plugin cases"
        status: pass
    human_judgment: false
  - id: D5
    description: "A real SIGKILL at each of 11 persisted seams leaves a usable release; a fresh process serves the expected release with correct stale status and pack list, user metadata is byte-exact, and a later run finishes the install"
    requirement: "CAT-05"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/artifacts#real killed-process recovery (D-07)"
        status: pass
    human_judgment: false
  - id: D6
    description: "The five install failures (interrupted download, corrupt hash, unsupported schema, incompatible client, low disk) and both rollback modes keep the prior release, a byte-identical pointer and seeded identity notes and legacy saved references"
    requirement: "CAT-05"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/artifacts#the five install failures keep the prior release and every user note (D-07)"
        status: pass
    human_judgment: false
  - id: D7
    description: "Optional packs install whole, carry over an upgrade or are dropped by an explicit choice, remove without touching identity metadata (missing coverage with scope and reason, never absence), and readers pinned to a release keep reading it"
    requirement: "CAT-05"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/artifacts#optional packs and concurrent readers"
        status: pass
    human_judgment: false
  - id: D8
    description: "The Kotlin and Swift free-space handlers compile and report real bytes on a device"
    requirement: "CAT-05"
    verification: []
    human_judgment: true
    rationale: "No Android build or device run was possible (Gradle fails on this host's JDK 25) and the Swift file was only syntax-parsed; recorded in WINDOWS.md as unrun, due in Phase 20."
  - id: D9
    description: "docs/catalogue-pack-format.md and the runtime-contracts lifecycle section describe the shipped behaviour and name what is not covered"
    verification: []
    human_judgment: true
    rationale: "Whether the prose is accurate and complete is a reading judgment; its code claims were checked against the source by the author, not by a test."

duration: 26min
completed: 2026-12-18
status: complete
---

# Phase 15 Plan 05: Device upgrade, rollback and crash recovery Summary

**An installed catalogue release now upgrades through a bounded, free-space-checked candidate that serves nothing until its core opens, survives a real SIGKILL at every one of 11 persisted seams, rolls back in both modes, and installs and removes optional packs, with identity notes and saved references left byte-exact throughout.**

## Performance

- **Duration:** about 26 min (measured from the previous commit's timestamp to the last task commit; the dispatch clock was not captured)
- **Completed:** 2026-12-18
- **Tasks:** 2 (one tracer, one TDD)
- **Files:** 2 created, 8 modified (plus this SUMMARY)

## Accomplishments

- **Candidate before active.** `active.json` is now a three-slot pointer (schema 2; the plan 01 single-release file still reads). An install stages, validates by opening the staged tree as a reader, renames into `releases/<id>/` and records a *candidate*. The next read, or `install` with `confirmNow`, opens the candidate's core; only then is the pointer swapped, with the former active as `previous`, and only after that is the previous directory deleted (unless pinned or `retainPrevious`). If the core cannot open, the active release keeps serving as `stale` with its own release as provenance.
- **Space and resume.** Before writing anything the installer reads free bytes (`astr/catalogue_storage`: Android `StatFs.availableBytes`, iOS volume available capacity) and needs the remaining bytes plus 4 MiB workspace plus a 10 percent margin (at least 8 MiB). Unknown space is a typed `spaceUnknown` refusal. Staging is named for the exact manifest and pack choice, files are `.part` until their hash matches, and a retry hashes the local prefix and asks the source only for the bytes after it. A full volume mid-write is `lowDisk` and keeps the verified prefix; bytes that fail length, hash or validation are deleted.
- **Recovery.** A fresh `InstalledCatalogue` runs one recovery pass before its first read: temp pointer files, unreferenced release directories (never while the pointer is unreadable, never a pinned release), spent pack staging, trash and 14-day-old staging are removed, a candidate with no directory is dropped, and the pointer's pack list is rewritten to match the files.
- **Rollback, packs, readers.** `rollback` switches to the previous release while it exists and opens, otherwise stages an older verified release from a source and activates it only after its core opens, refusing with `noRollbackTarget` when it has neither. `installPack` renames dependency-first pack directories into the active release whole and only from the source that published that exact release. `removePack` moves the pack aside, updates the pointer, then deletes, and refuses while another pack needs it or a reader pins the release. `lease`/`withReader` pin a release; the lookup and detail paths use them.
- **Real kills.** `catalogue_crash_worker.dart` runs the production transaction as a host Dart process, prints each seam, and holds at the requested one; the test kills that VM with SIGKILL, reopens in a new process, reads through the production providers, and runs a third process to finish.

## Task Commits

1. **Task 1 (tracer): upgrade through a bounded candidate and reopen after interruption** - `9d35986` (feat)
2. **Task 2 (TDD) RED: killed-process, rollback, pack and reader tests** - `d785345` (test)
3. **Task 2 (TDD) GREEN: rollback, pack install and removal, and the documentation** - `02a2a2c` (feat)

No REFACTOR commit: nothing needed cleaning after GREEN.

Tracer gate: `flutter test --no-pub test/features/catalog/data/artifacts` passed end to end after Task 1 (34 tests), so expansion proceeded.

## Task 1 reporting: specification, implementation, mirrors, tests, evidence

| Category | Paths |
| --- | --- |
| Specification / API | `docs/catalogue-spec.md` sections 7 and 8; `docs/runtime-contracts.md` "Installed catalogue release lifecycle (Phase 15, plan 05)" and the Cache ownership row; `docs/catalogue-pack-format.md` "Device install, candidate and confirmation" |
| Implementation | `lib/features/catalog/data/artifacts/catalogue_installer.dart`, `catalogue_disk_space.dart`, `catalogue_release_reader.dart`; `lib/features/catalog/presentation/providers/catalogue_artifacts_provider.dart`; `android/app/src/main/kotlin/com/astr/app/MainActivity.kt`; `ios/Runner/AppDelegate.swift` |
| Reference | `lib/core/engine/database/database_service_mobile.dart` (left independent); `lib/core/data/data_envelope.dart` (stale availability keeps its own provenance); 15-01 SUMMARY handoff notes |
| Source mirrors | Not applicable: no website component or Flutter design-system file changed, so there is no `content/flutter` mirror to sync. |
| Tests | `test/features/catalog/data/artifacts/catalogue_release_test.dart` (group "device upgrade through a bounded candidate", 8 tests) |
| Handoff evidence | Commands and results under Verification below |

The actual Android runner is `android/app/src/main/kotlin/com/astr/app/MainActivity.kt` (namespace `com.astr.app`; `applicationId` is `com.astr.vansh.fyi`), confirmed before editing. iOS registers through the existing `FlutterPluginRegistrant` in `AppDelegate.swift`.

## Task 2 reporting: specification, implementation, mirrors, tests, evidence

| Category | Paths |
| --- | --- |
| Specification / API | `docs/catalogue-spec.md` sections 7 and 8; `docs/catalogue-pack-format.md` (candidate, seams, pack lifecycle, rollback, what is not covered); `docs/runtime-contracts.md` lifecycle section |
| Implementation | `catalogue_installer.dart` (`rollback`, `installPack`, `removePack`, `recover`, `confirm`, `prune`) and the `InstalledCatalogue` wrappers in `catalogue_release_reader.dart` |
| Reference | `lib/features/catalog/data/owned_cache/catalogue_recents_store.dart` (`CatalogueIdentityNotes`, the five-key note container seeded in the tests); `lib/features/catalog/domain/identity/saved_object_reference.dart` (legacy reference shape) |
| Source mirrors | Not applicable: no website or design-system change. |
| Tests | `catalogue_release_test.dart` groups "real killed-process recovery (D-07)" (13 tests), "the five install failures keep the prior release and every user note (D-07)" (6), "optional packs and concurrent readers" (7); child process `catalogue_crash_worker.dart` |
| Handoff evidence | Commands and results under Verification below |

## TDD gate (Task 2)

- **RED:** `d785345`. `rollback`, `installPack` and `removePack` were declared and threw `UnimplementedError` so the suite compiles; the 11 SIGKILL seam tests and the other new tests that exercise Task 1 behaviour passed at once. 52 tests, 44 passed, 8 failed: `SIGKILL during a pack install`, `SIGKILL during a pack removal`, `5 rollback: both modes ...`, `a previous release that no longer opens is refused ...`, `a pack installs into the active release whole ...`, `a pack from a source that names another release is refused`, `removing a pack keeps identity ...` and `removing a pack is refused while a reader pins the release`. Semantic assessment: the code compiled and the rest of the suite ran, so the failures are the intended missing pack and rollback behaviour (the `UnimplementedError` text names `rollback`, `installPack` and `removePack`), not a syntax, import or fixture fault. Flutter's reporter has no supported evidence adapter, so `gsd_run check tdd-red-evidence` was not run; the assessment is manual, as in plan 15-01.
- **GREEN:** `02a2a2c`. All 60 tests pass.
- **REFACTOR:** none.
- The RED commit carries a small non-test shim (the three throwing methods) so the tests compile. That is a departure from "tests only" and is listed below.

## Verification

| Command | Result |
| --- | --- |
| `flutter test --no-pub test/features/catalog/data/artifacts` | 60 tests, all passed (about 36 s; the 13 real-process tests run three child processes each) |
| `flutter test --no-pub test/features/catalog` | 465 tests, all passed |
| `flutter test --no-pub test/app test/core/engine/database` | 106 tests, all passed |
| `flutter analyze --no-pub lib/features/catalog test/features/catalog` | 0 errors; one pre-existing `unused_field` warning in `object_detail_notifier.dart`; infos only otherwise |
| `xcrun swiftc -parse ios/Runner/AppDelegate.swift` | syntax parses; no type check against Flutter |

Not run, with reasons: any Android build or Kotlin compile (`./gradlew :app:compileDebugKotlin` fails on this host with a JDK 25 incompatibility); any iOS build or device run; any device measurement of the native free-space calls or the space numbers (Phase 20, owner-deferred); a real full disk (ENOSPC is injected at the write seam); any website check (no website change); any call to the production Worker, R2 or D1 (forbidden for this phase); Python tests (`scripts/` untouched by this plan).

## Decisions Made

See `key-decisions` above. Two worth restating: with D-08 pruning the previous release is deleted right after confirmation, so rollback mode 1 is reachable only when `retainPrevious` is set or a reader still pins it, and mode 2 (stage an older verified release from a source) is the normal path; and pins are in-process, so a second process on the same root is unsupported rather than guarded.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Spent pack staging was never recovered**
- **Found during:** Task 2 GREEN (the pack-install kill test at `packPlaced`)
- **Issue:** After a kill between placing a pack and writing the pointer, a retry is refused as already installed and the pack's staging directory (manifest and emptied `packs/`) stayed until the 14-day sweep.
- **Fix:** Recovery deletes a pack staging directory once no file remains under its `packs/`; dependency-first placement was added in the same change so a part-way kill never leaves a pack without its dependency.
- **Files modified:** `lib/features/catalog/data/artifacts/catalogue_installer.dart`
- **Commit:** `02a2a2c`

**2. [Rule 3 - Blocking] RED commit carries a compile shim**
- **Found during:** Task 2 RED
- **Issue:** Tests for `rollback`, `installPack` and `removePack` do not compile before those methods exist, and a load failure is not valid RED.
- **Fix:** The three methods were declared in the RED commit with `UnimplementedError` bodies; GREEN replaced them.
- **Commit:** `d785345`, `02a2a2c`

**3. [Rule 1 - Bug] Test 3 reused an edited manifest**
- **Found during:** Task 2 RED
- **Issue:** My schema and client edits accumulated on one manifest, so the second case still carried the first edit.
- **Fix:** Each edit now starts from the original manifest text.
- **Commit:** `d785345`

**Total deviations:** 3 (2 bugs, 1 blocking). **Impact:** none on scope.

### Plan-vs-reality notes (not code deviations)

- The plan asks to cover a pack that owns "the only index segment" and to return missing coverage when it is removed. The v1 format has no pack-owned index role (the alias index is a core file, exactly once), so that case cannot occur and has no test. Removing a pack was tested to keep identity, aliases and saved references and to answer missing coverage with the release and the pack named; the pack-owned-index rule is named under Pending expansion in `docs/catalogue-pack-format.md` and recorded in WINDOWS.md.
- The reader's refusal of a pack whose own dependency is not installed has no test, because the fixture release has one pack. It is recorded in WINDOWS.md.
- The plan's `<output>` says to keep the SUMMARY unstaged and `AGENTS.md` says never to stage `.planning`; the dispatch requires the SUMMARY to be committed. Only the SUMMARY was staged. `STATE.md`, `ROADMAP.md` and `WINDOWS.md` carry unrelated uncommitted owner edits, so they were updated in the working tree through the SDK and not staged or committed.
- Force-adding gitignored deliverables was not needed: `docs/catalogue-pack-format.md` and `docs/runtime-contracts.md` are already tracked.

## Known Stubs

None added. The generic detail icon for installed objects (`_iconFor`) from plan 15-01 is unchanged and still tracked in `.planning/WINDOWS.md`.

## Threat Flags

| Flag | File | Description |
| --- | --- | --- |
| threat_flag: native-method-channel | `android/.../MainActivity.kt`, `ios/Runner/AppDelegate.swift` | New `astr/catalogue_storage` channel takes a path string from Dart and returns one free-byte number for that volume. It reads no file content and writes nothing; the only caller passes the app-support directory or its nearest existing ancestor. |

## Issues Encountered

None blocking. Gradle on this host cannot compile the Kotlin change, so the Android handler is reviewed but unbuilt.

## Next Phase Readiness

Ready for plan 15-06 and 15-07. Phase 18 can rely on `InstalledCatalogue.withReader`, `status()` and the candidate/stale semantics. Phase 20 owes the device run of both native free-space handlers, measurement of the 4 MiB, 10 percent and 8 MiB space numbers, and a build of the Kotlin change.

## Self-Check: PASSED

Created files `lib/features/catalog/data/artifacts/catalogue_disk_space.dart` and `test/features/catalog/data/artifacts/catalogue_crash_worker.dart` exist; commits `9d35986`, `d785345` and `02a2a2c` are ancestors of HEAD; `git rev-list --count 51bab27..HEAD` returned 3 at SUMMARY time.
