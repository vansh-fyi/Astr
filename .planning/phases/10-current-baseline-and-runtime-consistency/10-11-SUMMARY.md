---
phase: 10-current-baseline-and-runtime-consistency
plan: "11"
subsystem: runtime
tags: [flutter, riverpod, current-input, catalogue, envelopes, object-detail, visibility-graph, design-system, docs]
status: complete
requires:
  - phase: 10-08
    provides: CurrentInput availability/limits, settledForKey, local Retry (AstrBusyAction, AstrStatus.actionBusy)
  - phase: 10-09
    provides: observerCivilDate / observingFrameDate keys, weatherHoursStateProvider, observerTime formatting
  - phase: 10-10
    provides: the precedent for keyed result/state provider pairs and staged-hunk docs commits
provides:
  - ICatalogRepository.getObjectData returning DataEnvelope<CelestialObject> (getObjectById stays as an adapter); CatalogObjectSource / CatalogSourceException seam
  - ObjectDetailState with the lookup envelope, retryable, request-generation ownership in ObjectDetailNotifier
  - objectEventsInputKeyProvider / objectEventsResultProvider / objectEventsStateProvider (ObjectEvents, ObjectInputUnsupported, ObjectInputMissing, canRetryCalculation, observerClock, formatUtcOffset)
  - visibilityGraphInputKeyProvider / visibilityGraphResultProvider / visibilityGraphStateProvider (the notifier and its calculateGraph are gone)
  - locationOffsetLabelProvider as Provider<String?> (null while the selection is unresolved)
  - ObjectDetailScreen, ObjectListItem, CelestialDetailSheet and VisibilityGraphWidget on the keyed projections
affects: [10-12, Phase 11 typed events, Phase 12+ catalogue sources]
actuals:
  tokens: 51500
  tasks: 2
  commits: 6
plan_head_before: 241ffb619e4cc91a6567928c5dcc16083874fa07
plan_head_after: b393a1da3c168235817c1e247f47f094aeb20b98
tech-stack:
  added: []
  patterns:
    - "A catalogue miss is missing coverage unless a source declares a complete, authoritative lookup (isComplete); transport failures keep their reason, unreadable or mismatched data is corrupt"
    - "A completed detail lookup builds a new state (never copyWith) and is owned by a request generation, so a late or disposed answer cannot overwrite a newer one and a retry clears the error"
    - "Observer-dependent object facts (events, graph) are CurrentInputs keyed by object + place + date/night; identity facts stay while they reload"
    - "A null event from the legacy interface is unknown (Unavailable), never a confident never-rises/never-sets; a thrown failure is a failure for the key"
    - "A fixed-height graph frame keeps its height for the plot; a status inside it grows with the text scale, and a failure's explanation and busy Retry sit under the frame"
key-files:
  created:
    - test/features/catalog/presentation/providers/object_input_state_test.dart
    - website/content/source/lib/features/catalog/domain/repositories/i_catalog_repository.dart
    - website/content/source/lib/features/catalog/data/repositories/catalog_repository_impl.dart
    - website/content/source/lib/features/catalog/presentation/providers/object_detail_notifier.dart
    - website/content/source/lib/features/catalog/presentation/providers/rise_set_provider.dart
    - website/content/source/lib/features/catalog/presentation/providers/visibility_graph_notifier.dart
    - website/content/source/lib/features/catalog/presentation/screens/object_detail_screen.dart
  modified:
    - lib/features/catalog/domain/repositories/i_catalog_repository.dart
    - lib/features/catalog/data/repositories/catalog_repository_impl.dart
    - lib/features/catalog/presentation/providers/object_detail_notifier.dart
    - lib/features/catalog/presentation/providers/rise_set_provider.dart
    - lib/features/catalog/presentation/providers/visibility_graph_notifier.dart
    - lib/features/catalog/presentation/screens/object_detail_screen.dart
    - lib/features/catalog/presentation/widgets/visibility_graph_widget.dart
    - lib/features/catalog/presentation/widgets/object_list_item.dart
    - lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart
    - lib/core/utils/timezone_helper.dart
    - docs/runtime-contracts.md
    - website/content/catalogue-paths.mdx
    - website/content/planets-sky.mdx
    - website/content/components/object-graph.mdx (10-11 hunks only)
    - website/content/components/readout.mdx (owner-untracked; edited in place, not committed)
    - website/content/source/manifest.json (10-11 lines only)
    - website/content/source/lib/features/catalog/presentation/widgets/visibility_graph_widget.dart
    - website/content/source/lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart
    - test/features/catalog/data/repositories/catalog_repository_impl_test.dart
    - test/features/catalog/presentation/providers/object_detail_notifier_test.dart
    - test/features/catalog/presentation/screens/object_detail_screen_test.dart
    - test/features/catalog/presentation/widgets/visibility_graph_widget_test.dart
    - test/features/catalog/presentation/widgets/object_list_item_test.dart
    - test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart
    - test/features/dashboard/presentation/widgets/highlights_feed_test.dart
    - test/features/dashboard/presentation/widgets/conditions_card_test.dart
  deleted:
    - test/features/catalog/presentation/providers/object_detail_notifier_test.mocks.dart
key-decisions:
  - "10-11: getObjectData is the repository boundary. A seed miss is missingCoverage (no Retry); confirmedAbsence needs a source whose isComplete is true, which the bundled 32-object seed never is; offline/timeout/rate-limit keep their FailureReason; FormatException and a payload that is not the requested object are corrupt. No dataset or source was adopted."
  - "10-11: Identity facts (object) outlive a failed reload; the envelope and error describe the latest lookup and are replaced, not copied, when a lookup completes."
  - "10-11: Object events are keyed by object + place + local date (bodies) or observing frame (fixed objects). A null time is unknown: it reads Unavailable, and an all-null answer says Rise and set unknown. Typed event outcomes stay Phase 11."
  - "10-11: The visibility graph is keyed by object + place + observing frame, never waits for weather, and reads its cloud layer from weatherHoursStateProvider (keyed by place). No-night is a confirmed no-night result; an entry with no sky position is unsupported with no Retry."
  - "10-11: locationOffsetLabelProvider is null until the place resolves; the phone's offset is never used. Detail times, list rows and the sheet read through observerClock."
requirements-completed: [DOC-01, DOC-02, RUN-01, RUN-02]
coverage:
  - id: D1
    description: "Catalogue repository returns detail lookups in an envelope: seed hit, seed miss as missing coverage, evidence-backed absence only from a complete source, offline/corrupt/mismatched data never 'not found'"
    requirement: RUN-02
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/catalog_repository_impl_test.dart (20 tests)"
        status: pass
    human_judgment: false
  - id: D2
    description: "Detail notifier keeps the envelope, owns requests by generation (late, out-of-order and disposed answers dropped), clears errors on a successful retry, and never consumes another object's answer"
    requirement: RUN-02
    verification:
      - kind: unit
        ref: "test/features/catalog/presentation/providers/object_detail_notifier_test.dart (12 tests)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Rise/set/transit and the visibility graph follow object + place + date/night: pending first frame on A->B and date change, late replies rejected, quiet minute ticks, null is unknown, thrown failure unavailable, no-night/unsupported/missing local states, recovered retry clears the error, offset label withheld until the place resolves"
    requirement: RUN-01
    verification:
      - kind: unit
        ref: "test/features/catalog/presentation/providers/object_input_state_test.dart (22 tests)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Detail screen, list row, celestial sheet and graph widget render the lookup outcomes and keyed states with local reasons, a busy Retry only where it helps, place-time clocks, identity facts kept across a place change, and 200% text without overflow"
    requirement: DOC-02
    verification:
      - kind: automated_ui
        ref: "test/features/catalog/presentation/screens/object_detail_screen_test.dart (17), widgets/visibility_graph_widget_test.dart (11), widgets/object_list_item_test.dart (4), test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart and highlights_feed_test.dart (71 in the six-file run)"
        status: pass
      - kind: unit
        ref: "timeout 1500 flutter test --timeout 60s (full suite, 1205 passed, 12 skipped, 0 failed)"
        status: pass
    human_judgment: false
  - id: D5
    description: "Source-backed catalogue-paths, planets-sky and object-graph pages, runtime contract, source mirrors and manifest for the new contracts"
    requirement: DOC-01
    verification:
      - kind: other
        ref: "webcheck-narrow.sh on the staged index: tsc, lint, build, build:turbo, check, check --http prod all rc=0 (11-t1web, 11-t2web)"
        status: pass
    human_judgment: false
  - id: D6
    description: "Object detail through place/date changes, absent weather, pending/error/unsupported events and recovered retry; actual desktop/narrow component examples, 200% text, Red Mode and reduced motion (plan human-check)"
    requirement: DOC-02
    verification: []
    human_judgment: true
    rationale: "No simulator or browser capture, no live 200% text, Red Mode or reduced-motion review was taken in this run; only widget tests (including a 200% text case) and website builds ran. Visual acceptance is left to verify-work."
duration: 23 min
completed: 2026-11-02
---

# Phase 10 Plan 11: Truthful object detail and observer-keyed events and graph Summary

**Object detail now keeps what its lookup actually established (a seed miss is missing coverage, not absence; offline and unreadable data are never "not found") and owns its requests by generation. Rise, set, transit and the visibility graph are keyed by object, place and date or night: a new selection is placeholders in the first frame while the name and magnitude stay, a null event reads Unavailable rather than "never rises", a thrown failure is unavailable with a busy Retry, and times and the UTC offset are the observed place's, never the phone's.**

## Performance

- **Duration:** 23 min (wall clock)
- **Started:** 2026-11-02T17:56:27Z
- **Completed:** 2026-11-02T18:19Z
- **Tasks:** 2 of 2
- **Files changed:** 33 across 6 commits (3557 insertions, 946 deletions)

## Accomplishments

- **Task 1: repository and request ownership.**
  - `ICatalogRepository.getObjectData` returns the lookup in an envelope with the source's provenance. `getObjectById` stays as a flattened adapter.
  - A small `CatalogObjectSource` seam says what a miss means. The bundled seed is a 32-object starter set and never complete, so its miss is `missingCoverage`. `confirmedAbsence` needs a complete source. No dataset or source was adopted.
  - Offline, timeout and rate limit keep their reason. `FormatException`, a mismatched id and a nameless payload are `corrupt`. A blank id is an unsupported request.
  - `ObjectDetailState` retains the envelope and exposes `retryable`. `ObjectDetailNotifier.loadObject` owns state by generation: an earlier, out-of-order or post-dispose answer is dropped, and success builds a new state, so the error clears.
- **Task 2: observer-keyed events and graph.**
  - `objectEventsStateProvider(object)` keys a body's events by place and local date, and a fixed object's by place and observing frame. The shared selection is awaited: pending, never all-null events.
  - A null time is unknown, a thrown failure or an empty trajectory is a failure, and an entry with no ephemeris body and no RA/Dec is unsupported (no Retry, no support claim).
  - `visibilityGraphStateProvider(objectId)` is keyed by object, place and observing frame. It replaces the notifier: a minute tick no longer reloads the graph, the old explicit `calculateGraph` call is gone, and the cloud layer reads the place's keyed weather hours.
  - **Screens.**
    - `ObjectDetailScreen` states the lookup outcome (missing coverage, absence, unreadable, unavailable) with Retry only where it helps.
    - It keeps identity facts across a place change, shows loading cells for the new key, and reads Unavailable or "Rise and set unknown" rather than `--:--`.
    - `ObjectListItem` and `CelestialDetailSheet` read the same keys, with clocks in the observed place's zone.
  - **Graph widget.** Loading, failed (explanation and busy Retry under the frame), no-night, unsupported and empty are local states. A status inside the frame grows with the text scale.
  - **Offset label.** `locationOffsetLabelProvider` is null until the place resolves.

## Task Commits

1. **Task 1: Preserve repository outcome and detail request ownership**
   - `bee675f`: test (RED)
   - `84fefea`: feat (GREEN, app and runtime contract)
   - `9e56170`: docs (site, source copies, manifest)
2. **Task 2: Separate current-observer events/graphs from identity facts**
   - `f73feba`: test (RED)
   - `bf44e96`: feat (GREEN, app and runtime contract)
   - `b393a1d`: docs (site, source copies, manifest)

**Plan metadata:** not committed. This skip is intentional (`skipped_commit_docs_false`): commit_docs=false and `.planning/` is never staged.

## TDD Gate Compliance

- Order: each `test(10-11)` commit precedes its `feat(10-11)` commit; no refactor commits. `workflow.tdd_mode` is false, so the RED/GREEN gate was not enforced and `gsd_run check tdd-red-evidence` was **not run**.
- **RED evidence is weaker than in 10-08 to 10-10.** Both RED states are compile-level failures against HEAD: the target API (`getObjectData`, `ObjectDetailState.envelope`, the keyed events and graph providers) did not exist. No HEAD copy with compile-only stubs was built, so there is no assertion-level RED. The behaviours were asserted for the first time against the final implementation.
- A deliberate mutation check of the key assertions was not run.

## Files Created/Modified

See `key-files`. Source copies are exact, byte-identical mirrors of the originals (87 copies match, `node scripts/sync-source.mjs --check`).

**New generated source paths** (all under `website/content/source/`):
- `lib/features/catalog/domain/repositories/i_catalog_repository.dart`
- `lib/features/catalog/data/repositories/catalog_repository_impl.dart`
- `lib/features/catalog/presentation/providers/object_detail_notifier.dart`
- `lib/features/catalog/presentation/providers/rise_set_provider.dart`
- `lib/features/catalog/presentation/providers/visibility_graph_notifier.dart`
- `lib/features/catalog/presentation/screens/object_detail_screen.dart`

`visibility_graph_widget.dart` and `celestial_detail_sheet.dart` were already registered and were resynced.

## Decisions Made

See `key-decisions`. Also:
- The graph frame keeps `AstrGraph.height` for the plot. A status inside it uses `max(AstrGraph.height, textScaler.scale(AstrGraph.height))`, so it stays readable at 200% while every 1x test still sees the documented height.
- Retry on the graph and the events is `ref.invalidate` of the keyed result. A same-key reload keeps the limitation (busy action), so nothing flickers, and a recovered answer is a fresh result.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Consumers and tests of the removed providers**
- **Found during:** Task 2.
- **Issue:** `riseSetProvider` and `visibilityGraphProvider` were read by `ObjectListItem` and `CelestialDetailSheet`, and overridden in four test files outside the task list.
- **Fix:** The two consumers moved to the keyed providers. `celestial_detail_sheet_test`, `highlights_feed_test`, `object_list_item_test` and `conditions_card_test` were rewritten or trimmed to match. Both old providers were removed, so no flattened, confident path remains.
- **Files modified:** `object_list_item.dart`, `celestial_detail_sheet.dart` and those tests.
- **Commits:** `f73feba`, `bf44e96`

**2. [Rule 3 - Blocking] Fake repository and generated mocks**
- **Found during:** Task 1.
- **Issue:** `conditions_card_test.dart`'s `_FakeCatalogRepository` no longer satisfied the interface. The generated `object_detail_notifier_test.mocks.dart` would not compile against it.
- **Fix:** The fake gained `getObjectData`. The notifier test now uses a hand-written scripted repository, so the generated mocks file was deleted (regeneration was not needed).
- **Commit:** `84fefea`

**3. [Rule 1 - Bug] `TimezoneHelper.formatOffset` wrote the sign twice west of Greenwich**
- **Found during:** Task 2, while building the offset label.
- **Issue:** Offsets west of UTC rendered as `UTC--5`.
- **Fix:** `hours.abs()`, tested through `formatUtcOffset` for `+5:30`, `-5`, `-3:30` and `+0`. The file is outside the plan's list, but the label path is this plan's.
- **Commit:** `bf44e96`

**4. [Rule 1 - Bug] A graph failure status overflowed the fixed frame**
- **Found during:** Task 2 tests.
- **Issue:** Title, explanation and a Retry button overflowed the 191-high frame, and would overflow further at 200%.
- **Fix:** The explanation and Retry sit under the frame, and the frame height scales with the text scale for statuses only.
- **Commit:** `bf44e96`

**5. [Rule 2 - Missing critical] An empty trajectory was a "never rises" result**
- **Found during:** Task 2.
- **Issue:** The old fixed-object path returned all-null events when the trajectory had no points, and swallowed every exception into the same nulls.
- **Fix:** An empty trajectory and any thrown error are failures for the key.
- **Commit:** `bf44e96`

**Total deviations:** 5 auto-fixed (2 Rule 3, 2 Rule 1, 1 Rule 2).
**Impact on plan:** each was needed for compilation, correctness or truthfulness. There is no new dependency, no new dataset or source, no formula change and no engine event semantics.

### Scope notes

- **Owner hunks left unstaged.**
  - `website/content/components/object-graph.mdx`: only the 10-11 hunks were staged, as a HEAD-based blob. The owner's 15 edits (description, usage, API rows and token rows) stay in the working tree.
  - `website/content/source/manifest.json`: only the six 10-11 lines were staged. The owner's manifest deletions and the `night_picker_sheet.dart` addition stay in the working tree.
  - Nothing under `.planning/` and no root `CLAUDE.md` was staged.
- **Untracked owner file edited in place, not committed:** `website/content/components/readout.mdx` gained one paragraph on the celestial sheet's TRANSIT, SET and TIMEZONE readouts. It was left uncommitted, following the 10-03 and 10-10 precedent, so the owner commits it with their page.
- **No shared variant was added.** The graph's states reuse `AstrStatus` and `AstrBusyAction`, which already carry loading, empty, unavailable, error and busy Retry, so there was no React, canonical or app mirror work. **The object-graph page's live preview still shows only the data state.** The other states are documented in a table, and shown live on the Status page, not on the graph page.
- **Not changed:** search, listing and Recents, the catalogue storage, the engine's event semantics (Phase 11) and the full object detail layout beyond the two time cells.

## Issues Encountered

- `flutter analyze` on the changed files reports no errors. The one warning (`_ref` unused in `ObjectDetailNotifier`) is a field the previous code also left unused, and the constructor signature is kept for the existing tests.
- `TimezoneHelper.formatOffset` has no other callers, so the sign fix has no other effect.

## Verification

- **Focused tests:**
  - Task 1: `catalog_repository_impl_test` (20) and `object_detail_notifier_test` (12), together with the screen and `conditions_card_test` in the same run: 48 passed.
  - Task 2: `object_input_state_test` (22), `object_detail_screen_test` (17), `visibility_graph_widget_test` (11), `object_list_item_test`, `celestial_detail_sheet_test` and `highlights_feed_test`: 71 passed across the six files.
- **Full Flutter suite:** `timeout 1500 flutter test --timeout 60s`: 1205 passed, 12 skipped, 0 failed (`scratchpad/11-full-suite.log`).
- **Analysis:** `flutter analyze` on `lib/features/catalog`, the celestial sheet, `timezone_helper.dart` and the touched tests reports no errors and the one pre-existing warning above.
- **Website:** all six ordered checks ran on a narrow export of the staged index for each docs commit, all rc=0: tsc, lint, build, build:turbo, check, check --http prod.
  - Task 1: `scratchpad/11-t1web`.
  - Task 2: `scratchpad/11-t2web`.
  - Source copies: 87 match the repository.
- **Not run:**
  - Desktop and narrow screenshots of the changed docs pages.
  - Any simulator or device run of the object detail screen.
  - Live 200% text, Red Mode and reduced-motion review. The widget tests cover 200% text with no overflow, and nothing covers Red Mode.
  - No scientific qualification is claimed, and no Phase 11 event semantics or later catalogue coverage.

## Known Stubs

None. The bundled seed is documented as a 32-object starter set, not a catalogue; `CatalogObjectSource.isComplete` is false for it by design.

## Threat Flags

None new.
- T-10-21: a catalogue miss is missing coverage, absence needs a complete source, and a null event is unknown.
- T-10-22: late detail and graph answers are rejected by request generation and by observer key; disposal and retry races are tested.

## User Setup Required

None.

## Open items for end-of-phase human verification

The plan's `<human-check>` (not done here, human_verify_mode is end-of-phase):
- Object detail across place and date changes: the name and magnitude stay, and the rise and set cells show placeholders, then the new place's times.
- Absent weather: the graph shows without cloud and the caption reads loading or unavailable.
- Pending, failed and unsupported events, and a recovered retry.
- Actual desktop and narrow docs pages (`/planets-sky`, `/catalogue-paths`, `/components/object-graph`).
- 200% text, Red Mode and reduced motion on the object detail screen and its graph.

## Next Phase Readiness

Ready for 10-12. Phase 11 owns typed events and height conventions, which will replace the null-as-unknown reading.

---
*Phase: 10-current-baseline-and-runtime-consistency*
*Completed: 2026-11-02*

## Self-Check: PASSED

All six commits (bee675f, 84fefea, 9e56170, f73feba, bf44e96, b393a1d) are ancestors of HEAD. Measured: 6 commits since `241ffb6`. The new test file, the six new source copies and this SUMMARY exist on disk. The full suite passes (1205 passed, 12 skipped).
