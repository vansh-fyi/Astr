---
phase: quick-261219-gam
plan: 01
type: execute
wave: 1
depends_on: []
files_modified:
  - lib/features/catalog/data/artifacts/catalogue_installer.dart
  - website/content/source/lib/features/catalog/data/artifacts/catalogue_installer.dart
  - scripts/catalogue_release.py
  - scripts/test_catalogue_release.py
  - test/features/catalog/data/artifacts/catalogue_release_test.dart
  - docs/catalogue-pack-format.md
  - docs/runtime-contracts.md
  - website/content/flutter/catalogue_status_example.dart
  - website/src/components/app/catalogue-status-example.tsx
  - website/content/catalogue-paths.mdx
  - test/features/catalog/presentation/catalogue_status_example_test.dart
autonomous: true
requirements: [WR-04, WR-08]
estimate:
  tokens: 70000
  raw_tokens: 70000
  tasks: 3
  confidence: low
must_haves:
  truths:
    - A rollback that switches back to the previous release and discards a staged-but-unconfirmed candidate says so in its result (CatalogueRollbackResult names the dropped candidate release id), and the next read does not re-activate the release that was rolled away from.
    - A staged rollback from a source refuses a release whose manifest created_at is strictly later than the active release's, with the typed reason rollbackNotOlder; the refusal changes nothing (pointer file, release directories and staging are byte-identical) and the active release keeps serving. An equal created_at is allowed.
    - A newer release that arrives while an unconfirmed candidate waits replaces that candidate, and a release id that was rolled away from can be installed again later without a releaseConflict.
    - Every CatalogueInstallReason has its own explicit note in the Flutter example (no catch-all); only hashMismatch, lengthMismatch, stagingInvalid and the manifest and pointer verification failures say "could not be verified"; Retry appears only where retrying can plausibly help; spaceUnknown has no Retry; releaseConflict reads as a non-failure with no Retry.
    - The web example mirrors every Dart lead and Retry rule, and the catalogue-paths page table lists every outcome the playground can show.
    - The owner's uncommitted edits in website/content/catalogue-paths.mdx and website/src/components/app/catalogue-status-example.tsx are preserved in place, and both files remain uncommitted, unstaged and unstashed.
  artifacts:
    - path: lib/features/catalog/data/artifacts/catalogue_installer.dart
      provides: CatalogueInstallReason.rollbackNotOlder, CatalogueRollbackResult.droppedCandidateId, the mode 1 report and the mode 2 ordering check.
    - path: website/content/source/lib/features/catalog/data/artifacts/catalogue_installer.dart
      provides: Byte-identical synced copy of the installer.
    - path: test/features/catalog/data/artifacts/catalogue_release_test.dart
      provides: Rollback ordering, dropped-candidate report and smooth roll-in tests.
    - path: website/content/flutter/catalogue_status_example.dart
      provides: Exhaustive reason-to-note mapping with Retry rules.
    - path: test/features/catalog/presentation/catalogue_status_example_test.dart
      provides: A table-driven test over every CatalogueInstallReason.
  key_links:
    - from: lib/features/catalog/data/artifacts/catalogue_installer.dart
      to: lib/features/catalog/data/artifacts/catalogue_manifest.dart
      via: CatalogueManifest.createdAt compared (fixed UTC form, so text order is time order) between the source's manifest and the active release's manifest.json
    - from: website/content/flutter/catalogue_status_example.dart
      to: website/src/components/app/catalogue-status-example.tsx
      via: the same lead strings and Retry rules per reason, mirrored by hand
    - from: website/src/components/app/catalogue-status-example.tsx
      to: website/content/catalogue-paths.mdx
      via: CATALOGUE_CASES order equals the Outcome table row order
---

<objective>
Close the two Phase 15 review findings that 15-REVIEW-FIX.md skipped for a product decision. The owner has now delegated those decisions, and they are the locked decisions below.

Purpose: new catalogue releases roll in smoothly and a rollback never strands the user.

Locked decisions (owner-delegated for this quick task):
- D-01 (WR-04 mode 1): switching back to the previous release deliberately DROPS a staged-but-unconfirmed candidate, because keeping it would let the next read re-activate the release just rolled away from. The drop is reported through a new optional field on CatalogueRollbackResult naming the dropped candidate release id.
- D-02 (WR-04 mode 2): release ordering is the manifest `created_at`. A staged rollback whose release has a strictly LATER created_at than the active release is refused with a new typed CatalogueInstallReason (rollbackNotOlder), the staged copy is discarded and the active release keeps serving. An equal created_at is allowed (the existing fixtures share one timestamp).
- D-03 (WR-04 tests): mode 1 reports the dropped candidate; mode 2 refuses a newer release and changes nothing; a newer release arriving replaces an unconfirmed candidate; a release id rolled away from can be installed again later. Fix only genuine breaks the tests find.
- D-04 (WR-04 docs): docs/catalogue-pack-format.md and docs/runtime-contracts.md state the ordering rule and the dropped-candidate report.
- D-05 (WR-08 Dart): map EVERY CatalogueInstallReason explicitly in catalogueNote with an exhaustive switch and no catch-all, using the wording table in Task 2.
- D-06 (WR-08 mirror): mirror the mapping in the TSX example (extend the updateFailure kinds), cover it in test/features/catalog/presentation/catalogue_status_example_test.dart, and keep website/content/catalogue-paths.mdx consistent with the table it states.
- D-07 (hard constraints, carried into every task): website/content/catalogue-paths.mdx and website/src/components/app/catalogue-status-example.tsx hold the owner's UNCOMMITTED edits (focus restore after Retry, the wrapping choice group, the "Retained detail" label and the "Retained or evicted detail" table row). Edit them in place preserving every owner hunk. NEVER stage, commit, revert, checkout or stash those two files. Commit every other file by explicit path (no blanket add, no commit -a). No production endpoint (Cloudflare Worker, R2, D1) is touched. Planning documents are not committed by the executor. Every git commit message ends with the line: Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>

Why no tracer task: both findings are localized fixes behind paths that already run end to end (installer rollback, catalogueNote). No new layer is added, so a thin-slice task would prove nothing the existing rollback and example tests do not already prove. Task 1 and Task 2 use test-first steps instead.

Output: installer change with synced copy and tests, two doc updates, the exhaustive Dart note mapping with its test, the TSX mirror and mdx table (left uncommitted, as required), and a SUMMARY that states which two files remain uncommitted.
</objective>

<execution_context>
@/Users/hp/Desktop/Work/Repositories/Astr/.claude/gsd-core/workflows/execute-plan.md
@/Users/hp/Desktop/Work/Repositories/Astr/.claude/gsd-core/templates/summary.md
</execution_context>

<context>
@.planning/STATE.md
@CLAUDE.md
@website/AGENTS.md
@.planning/phases/15-catalogue-artifacts-and-owned-caches/15-REVIEW.md
@.planning/phases/15-catalogue-artifacts-and-owned-caches/15-REVIEW-FIX.md
@lib/features/catalog/data/artifacts/catalogue_installer.dart
@test/features/catalog/data/artifacts/catalogue_release_test.dart
@website/content/flutter/catalogue_status_example.dart
@website/src/components/app/catalogue-status-example.tsx
@test/features/catalog/presentation/catalogue_status_example_test.dart

Facts already established (do not re-derive):
- `_rollback` is in lib/features/catalog/data/artifacts/catalogue_installer.dart. Mode 1 writes a pointer holding only the previous release as active (this is what drops a candidate) and prunes. Mode 2 calls `_install(source, null)` then `_confirm()`. `_install` already replaces a waiting candidate by writing a new candidateRef and pruning, and already refuses an id the pointer references or whose directory exists with releaseConflict.
- `CatalogueManifest.createdAt` is a String that must match `YYYY-MM-DDTHH:MM:SSZ` (the decoder enforces it), so comparing the strings with compareTo orders by time. `_verifiedReleases` already sorts that way.
- The active release's manifest is read elsewhere in the installer with `CatalogueManifest.decode(File('${releaseDirectory(active.id).path}/manifest.json').readAsBytesSync())`. The source's manifest is read with `_readBucketManifest(source)`, which returns `(manifest, bytes, path)` after the pointer hash and the client rules are checked.
- `scripts/catalogue_release.py` `build_fixture(out_dir, release_id, created_at)` already accepts created_at, but the `build-fixture` CLI does not expose it. The Dart test helper `_World.create` shells out to that CLI, so the CLI needs a `--created-at` option to build releases with different times.
- `website/content/flutter/catalogue_status_example.dart` is a website-only file (the Flutter test imports it by relative path). It is NOT in the source-sync manifest. `website/content/source/manifest.json` DOES list lib/features/catalog/data/artifacts/catalogue_installer.dart, so the installer copy under website/content/source must be re-synced after the lib change and committed with it (precedent: commit 37f5521 committed the lib file, its test and the synced copy together).
- The Dart example test builds its real failures in setUpAll from Python-built releases; the new table-driven test constructs `CatalogueInstallException(reason)` directly and needs no new fixtures.
- Do NOT add any test or committed code that reads website/src/components/app/catalogue-status-example.tsx or website/content/catalogue-paths.mdx: those two files stay uncommitted, so a committed test that read them would fail on a clean checkout.
- website/AGENTS.md rules apply to the website edits: British spelling, short plain copy, no new component or token, report steps that were not run as not run. Its verification order is tsc, lint, build, build:turbo, check, then the HTTP check.
</context>

<tasks>

<task type="auto" tdd="true">
  <name>Task 1: WR-04 rollback ordering and dropped-candidate report (installer, tests, docs)</name>
  <files>lib/features/catalog/data/artifacts/catalogue_installer.dart, website/content/source/lib/features/catalog/data/artifacts/catalogue_installer.dart, scripts/catalogue_release.py, scripts/test_catalogue_release.py, test/features/catalog/data/artifacts/catalogue_release_test.dart, docs/catalogue-pack-format.md, docs/runtime-contracts.md</files>
  <read_first>
    lib/features/catalog/data/artifacts/catalogue_installer.dart (CatalogueInstallReason, CatalogueRollbackResult, _rollback, _install, _confirm, _prune, _readBucketManifest, _removePack for the active-manifest read pattern)
    test/features/catalog/data/artifacts/catalogue_release_test.dart (the _World helper at the top, the group named "the five install failures keep the prior release and every user note (D-07)" and its test "5 rollback: both modes keep a usable release and the metadata")
    scripts/catalogue_release.py (main, the build-fixture parser and branch) and scripts/test_catalogue_release.py (class CommandLine)
    docs/catalogue-pack-format.md (the "Roll back" bullet and the created_at row of the manifest table) and docs/runtime-contracts.md (the installed-release row of the cache table and the lifecycle paragraph that says "Rollback switches to the previous release while it exists")
  </read_first>
  <behavior>
    Installer behavior (all in the existing CatalogueInstaller; no new public method):
    - Mode 1 (previous release still opens): when the pointer holds a candidate, the result carries that candidate's release id in a new optional field droppedCandidateId; the pointer afterwards holds only the previous release as active (no candidate, no previous); the candidate directory is pruned; a later read does not re-activate it. With no candidate the field is null.
    - Mode 2 ordering: given a source whose manifest created_at is strictly later than the active release's, rollback throws CatalogueInstallException(reason rollbackNotOlder) before any pointer write, download or staging, so the pointer file, release directories and staging are byte-identical afterwards and the active release still serves. An equal created_at is accepted. A strictly earlier created_at is accepted and activates.
    - Mode 2 guard after staging: the source is read twice (once for the ordering check and once inside _install). If the second read yields a strictly later release, the staged release is discarded (candidate cleared and pruned) and the same typed reason is thrown, with the active release serving.
    - Mode 2 when the active release's manifest cannot be read or decoded, or when there is no active release: no ordering is known, so the ordering check is skipped and the rollback proceeds. A damaged active release must never block the rollback that is meant to get away from it.
    - Mode 2 also sets droppedCandidateId when a different waiting candidate was replaced by the staged release (the same silent drop WR-04 describes); it stays null when the staged release is the candidate that was already waiting.
    Smooth roll-in properties (expected to pass on the unchanged installer; fix only a genuine break):
    - Installing a newer release while an unconfirmed candidate waits replaces the candidate, prunes the old candidate directory, and reading then confirms the new candidate.
    - After a mode 1 rollback, installing the rolled-away release id again succeeds with no releaseConflict.
  </behavior>
  <action>
Pre-flight (D-07): run `git status --short` and `git diff --cached --name-only`. Confirm website/content/catalogue-paths.mdx and website/src/components/app/catalogue-status-example.tsx show as modified and nothing is staged. Do not touch those two files in this task.

Step A, Python CLI support for differing release times. In scripts/catalogue_release.py add an optional `--created-at` argument to the `build-fixture` parser with default DEFAULT_CREATED_AT, and pass it as the third argument of `build_fixture` in the build-fixture branch of `main`. Mention the option in the module docstring line that describes build-fixture. A malformed value must keep failing through the existing manifest validation (do not add a second validator). In scripts/test_catalogue_release.py, class CommandLine, add two tests using the existing `run_cli` helper: one builds with a later `--created-at` and asserts the written manifest's `created_at` equals it; one builds with a malformed value and asserts a non-zero exit with the manifest-validation reason on stderr.

Step B, test helper. In test/features/catalog/data/artifacts/catalogue_release_test.dart extend `_World.create` with an optional `createdAt` parameter that adds `--created-at` to the build-fixture arguments only when given, so every existing caller is unchanged.

Step C, write the failing tests first (RED). Add a new group named exactly `rollback ordering and release roll-in (WR-04)` after the "five install failures" group, with its own setUp creating the extra worlds it needs: `second` (release id fixture-2026-12-18.2, default created_at, equal to the base world's) and `newer` (release id fixture-2026-12-20.1, createdAt 2026-12-20T00:00:00Z), each disposed by addTearDown. Build installers with `InstalledCatalogue(rootResolver: () async => world.root, diskSpace: const FixedCatalogueDiskSpace(1 << 40), retainPrevious: true)` where a previous release is needed, as the existing test 5 does, and use `install(source, confirmNow: false)` to leave a candidate waiting. Use the existing helpers `_pointer`, `_pointerText`, `_releaseNames` and `_stagingNames`. Tests, per D-01, D-02 and D-03:
1. "mode 1 reports the candidate it drops and does not bring it back": install second (active second, previous base), leave `newer` as a waiting candidate, call rollback with no source. Expect mode switched, releaseId the base release, droppedCandidateId equal to the newer release id, pointer active base with no previous and no candidate, release directories only the base release, and a following status and activeReader read still serving the base release.
2. "mode 2 refuses a strictly newer release and changes nothing": base release active, `second` waiting as a candidate. Snapshot the pointer text, release names and staging names. rollback(source: newer.source) must throw CatalogueInstallException with reason rollbackNotOlder. Pointer text, release names and staging names equal the snapshots and status still serves the base release.
3. "mode 2 accepts an older release": install newer.source into the base root so it is active, then rollback(source: world.source). Expect mode staged, activated true, active the base release, droppedCandidateId null, no candidate, no stray release directory and empty staging.
4. "mode 2 discards a release that turns newer between the two source reads": write a small test source class that delegates to `second.source` until its second open of `pointer.json` and to `newer.source` from then on (count only opens whose path is `pointer.json`). With the base release active, rollback must throw rollbackNotOlder, leave no candidate, keep the base release active, leave only the base release directory and empty staging.
5. "a newer release replaces an unconfirmed candidate": base active, install second with confirmNow false, then install newer with confirmNow false. Release directories are the base and newer only (second pruned), the candidate is newer; a read through the production reader then confirms newer as active.
6. "a release rolled away from can be installed again": install second (previous base kept), rollback() to the base, then install second again with no releaseConflict and confirm it; active second, previous base, release directories base and second.
7. "mode 2 is not blocked by a damaged active manifest": base active; overwrite the active release's manifest.json with bytes that do not decode; rollback(source: newer.source) is allowed to proceed (no ordering is known) and does not throw rollbackNotOlder. Assert it completes as mode staged with the release the source names active (adapt the exact assertions to what the existing recovery path produces, and report any unexpected failure instead of weakening the assertion).
Also add `expect(<result>.droppedCandidateId, isNull)` for the mode 1 and mode 2 results in the existing test "5 rollback: both modes keep a usable release and the metadata". Run the new group with `flutter test --no-pub test/features/catalog/data/artifacts/catalogue_release_test.dart --plain-name "WR-04"` and confirm tests 1, 2, 3 and 4 fail for the expected reason (missing field, missing enum value, or newer release accepted) before changing the installer.

Step D, implement (GREEN) in lib/features/catalog/data/artifacts/catalogue_installer.dart:
- Add `rollbackNotOlder` to CatalogueInstallReason after noRollbackTarget with a `///` comment: the source names a release created after the installed one, so it is not a rollback (D-02).
- Add `final String? droppedCandidateId;` to CatalogueRollbackResult as an optional named constructor parameter (default null) with a `///` comment: the staged but unconfirmed candidate this rollback un-recorded, if any, so a caller can tell the person that update was set aside (D-01).
- In `_rollback`, capture the waiting candidate id from the pointer read at the top. In mode 1 pass it as droppedCandidateId and keep the existing write-prune-return order. Update the existing mode 1 comment to say the candidate is dropped on purpose and why (keeping it would let the next read re-activate the release rolled away from).
- In mode 2, after the "no source" refusal and BEFORE the block that clears a damaged previous release, read the source manifest with `_readBucketManifest(source)` and the active release's manifest from its directory. If the active manifest is unreadable or there is no active release, skip the check. If the source manifest's createdAt compares strictly greater, throw CatalogueInstallException(CatalogueInstallReason.rollbackNotOlder) with a message naming both release ids and both created_at values. Nothing is written or downloaded before this point.
- After `_install` returns in mode 2, compare `staged.manifest.createdAt` with the same active created_at. If it is strictly later, write the pointer with the candidate cleared, call `_prune()`, and throw the same typed exception (the discard path for a source that moved between its two reads).
- Set droppedCandidateId on the mode 2 result to the waiting candidate id only when one was waiting and it differs from `staged.releaseId`.
- Keep comments to the non-obvious why. No new public methods. If tests 5, 6 or 7 reveal a real break, make the smallest fix and say so in the SUMMARY; otherwise change nothing for them.

Step E, sync (D-07). Run `node website/scripts/sync-source.mjs`, then `node website/scripts/sync-source.mjs --check`. `git status --short website/content/source` must list only the installer copy; if any other copy differs, do not stage it and report it.

Step F, docs (D-04). In docs/catalogue-pack-format.md, extend the "Roll back" bullet: the ordering is the manifest `created_at` (fixed UTC form, so text order is time order); a staged rollback whose release is strictly later than the active release is refused with `rollbackNotOlder` before anything is downloaded or changed; an equal time is allowed; with no readable active manifest no ordering is known and the check is skipped; the switch-back mode drops a staged-but-unconfirmed candidate on purpose (otherwise the next read would re-activate the release rolled away from) and reports its release id in `droppedCandidateId`; a staged rollback that replaces a different waiting candidate reports it the same way. Add a short note to the `created_at` row of the manifest table that it also orders rollbacks. In docs/runtime-contracts.md update the installed-release row of the cache table and the lifecycle paragraph that describes rollback with the same two facts, in the file's existing terse style. Search both files and docs/catalogue-spec.md for any other sentence that describes rollback and make sure none contradicts the new rule (change only the two named docs unless a sentence is now false).

Step G, verify and commit. Run the verify command below, then `flutter analyze --no-pub` on the installer and the test file (only pre-existing info-level lints may remain). Commit by explicit path with the message `fix(15): WR-04 report the candidate a rollback drops and refuse a newer release` followed by a blank line and the line Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>. Stage exactly: lib/features/catalog/data/artifacts/catalogue_installer.dart, website/content/source/lib/features/catalog/data/artifacts/catalogue_installer.dart, scripts/catalogue_release.py, scripts/test_catalogue_release.py, test/features/catalog/data/artifacts/catalogue_release_test.dart, docs/catalogue-pack-format.md, docs/runtime-contracts.md. Before committing, `git diff --cached --name-only` must list exactly those seven paths and neither owner-dirty file.
  </action>
  <verify>
    <automated>python3 -m unittest discover -s scripts -p 'test_catalogue_release.py' && flutter test --no-pub test/features/catalog/data/artifacts/catalogue_release_test.dart --plain-name "WR-04" && flutter test --no-pub test/features/catalog/data/artifacts/catalogue_release_test.dart --plain-name "5 rollback" && node website/scripts/sync-source.mjs --check</automated>
  </verify>
  <done>
    The WR-04 group (7 tests) and the extended rollback test pass; the Python tests pass; the sync check reports every copy matching; the seven-file commit exists with the required trailer; both owner-dirty files are still modified, unstaged and absent from the commit; docs/catalogue-pack-format.md and docs/runtime-contracts.md state the ordering rule and the dropped-candidate report (D-01, D-02, D-03, D-04).
  </done>
</task>

<task type="auto" tdd="true">
  <name>Task 2: WR-08 exhaustive update-failure notes (Dart, TSX mirror, mdx table, test)</name>
  <files>website/content/flutter/catalogue_status_example.dart, test/features/catalog/presentation/catalogue_status_example_test.dart, website/src/components/app/catalogue-status-example.tsx, website/content/catalogue-paths.mdx</files>
  <read_first>
    website/content/flutter/catalogue_status_example.dart (catalogueNote)
    website/src/components/app/catalogue-status-example.tsx (CatalogueCase, CATALOGUE_CASES, catalogueNote, and the owner's uncommitted hunks)
    website/content/catalogue-paths.mdx (the "Offline and recovery states" section: playground, Outcome table and the paragraph under it)
    test/features/catalog/presentation/catalogue_status_example_test.dart (setUpAll, the loop over labelled outcomes)
    lib/features/catalog/data/artifacts/catalogue_installer.dart (CatalogueInstallReason after Task 1, with rollbackNotOlder)
    website/AGENTS.md (copy and workflow rules)
  </read_first>
  <behavior>
    Reason to note mapping (lead text; the full note is the lead, then a space, a middle dot, a space, and the existing "Showing release X" or "Showing the bundled catalogue" phrase). The existing manifest-reason check that answers "Update needs a newer app" for clientIncompatible and unsupportedSchema stays ahead of the switch and still wins.
    - sourceFailed: "Update interrupted", Retry.
    - hashMismatch, lengthMismatch, stagingInvalid, and also manifestHashMismatch, pointerInvalid and manifestRejected (any manifest reason other than the two version reasons): "Update could not be verified", Retry.
    - lowDisk: "Free space to update", no Retry.
    - spaceUnknown: "Free space could not be checked. The installed release stays available.", no Retry.
    - storageFailed: "Update could not be saved. The installed release stays available.", Retry.
    - releaseConflict: "This release is already installed", no Retry (not a failure).
    - readersActive: "Update paused while the catalogue is in use", Retry (the reader closing makes a retry plausible).
    - noRollbackTarget: "No earlier release is available", no Retry.
    - rollbackNotOlder: "That release is newer than the installed one", no Retry.
    - unknownPack: "That pack is not in this release", no Retry.
    - packDependencyMissing: "That pack needs another pack first", no Retry.
    - packRequired: "Another pack needs this one", no Retry.
    - releaseMismatch: "That pack is for a different release", no Retry.
    - noActiveRelease: "No release is installed yet", no Retry.
    Every other envelope path of catalogueNote (stale, offline, locally retained, nothing to say) is unchanged.
  </behavior>
  <action>
Pre-flight (D-07): confirm both owner-dirty files are modified and not staged. Capture which owner hunks exist by reading them (focus restore after Retry, wrapping choice group, "Retained detail" label, the "Retained or evicted detail" row and the keyboard-focus sentence). Edit those two files in place with the Edit tool only; never use checkout, restore, stash, reset or add on them.

Step A, Dart (D-05). In website/content/flutter/catalogue_status_example.dart replace the update-failure `switch` in `catalogueNote` with an exhaustive switch expression over `updateFailure.reason` that has one explicit arm per CatalogueInstallReason value and no catch-all arm, so adding a reason later is a compile error. Use the wording table in the behavior block verbatim as the lead strings (the two sentences for spaceUnknown and storageFailed are the owner's text and are kept whole, followed by the usual separator and release phrase). Group arms that share a lead. Keep the version-reason check before the switch. Update the doc comment above `catalogueNote` to say the mapping is explicit per reason and that Retry is offered only where a retry can plausibly help. Keep the file's existing formatting (it is dart-format clean at 80 columns); do not edit the widget below it.

Step B, write the tests first (D-06). In test/features/catalog/presentation/catalogue_status_example_test.dart add a table-driven test group that runs for every value of CatalogueInstallReason: pump CatalogueStatusExample with the `prior` envelope, a directly constructed CatalogueInstallException for the reason (for manifestRejected also cover one non-version manifest reason such as malformed, and keep the two version reasons asserting "Update needs a newer app" with no Retry), and an onRetry callback, then assert the exact semantics label `<lead> · Showing release <release>` and that the Retry control is present only for the reasons the behavior block marks as Retry. Add one assertion that the expectation map's keys equal CatalogueInstallReason.values so a new reason cannot ship without a decision. Leave the existing real-failure loop untouched. Run `flutter test --no-pub test/features/catalog/presentation/catalogue_status_example_test.dart` and confirm the new cases fail against the old mapping before step A is applied if you did step A first, then re-run to green (order the work so the red state is observed once). Do not add any test that reads the TSX or the mdx file (D-07: they stay uncommitted).

Step C, TSX mirror (D-06). In website/src/components/app/catalogue-status-example.tsx: introduce an exported string-literal union for the update-failure kinds that holds every CatalogueInstallReason name plus clientIncompatible and unsupportedSchema, and use it as the type of `CatalogueCase.updateFailure`. Replace the four-case switch inside `catalogueNote` with a call to a new small function that returns the CatalogueNote for a kind using an exhaustive switch with no default arm and a declared return type, so tsc rejects a missing kind. Reuse the exact lead strings and Retry rules from the behavior block, building the text as the lead, the same middle-dot separator and the existing `shown` phrase. Add three playground cases to CATALOGUE_CASES between "low-space" and "missing-coverage" so the order matches the table: key "not-saved", label "Not saved", updateFailure storageFailed; key "space-unknown", label "Space unknown", updateFailure spaceUnknown; key "already-installed", label "Already installed", updateFailure releaseConflict (all with the PRIOR envelope). Update the file's header comment only if it becomes untrue. Do not touch the retry-focus code, the choice-group call, the "Retained detail" case or any other owner hunk.

Step D, mdx table (D-06). In website/content/catalogue-paths.mdx, in the Outcome table of the "Offline and recovery states" section, add rows directly after the "Incompatible update or low space" row, in playground order: "Update could not be saved" (the verified release and saved references stay available; Retry once storage works), "Free space could not be checked" (the verified release stays available and nothing is started or written; no Retry, because the update is refused rather than guessed), and "Release already installed" (nothing changed and this is not a failure; no Retry). Add one sentence under the table saying the remaining install refusals (a pack or rollback the installer refuses, or a catalogue in use) have their own note in `catalogueNote`, each listed in the Flutter test, and that only a cause that can pass offers Retry. State no count that is not literally true of the table. Keep the "Retained or evicted detail" row and the keyboard-focus sentence exactly as the owner left them.

Step E, verify (steps not run must be reported as not run). Run the verify command below. Then from website/ run `npx tsc --noEmit`, `npm run lint` and `npm run check`. Run `npm run build` and `npm run build:turbo` only when no `next dev` process is running (`pgrep -fl "next dev"` prints nothing); otherwise report them as not run. The HTTP check (`npm run check -- --http prod`) needs a running production server; report it as not run unless one is already available. Run `flutter analyze --no-pub website/content/flutter/catalogue_status_example.dart test/features/catalog/presentation/catalogue_status_example_test.dart`.

Step F, commit. Stage exactly website/content/flutter/catalogue_status_example.dart and test/features/catalog/presentation/catalogue_status_example_test.dart by explicit path. Message: `fix(15): WR-08 give every install refusal its own update note`, a blank line, then the line Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>. `git diff --cached --name-only` must list exactly those two paths. The TSX and the mdx are NOT staged or committed; they stay as the owner's working-tree edits plus this task's additions.
  </action>
  <verify>
    <automated>flutter test --no-pub test/features/catalog/presentation/catalogue_status_example_test.dart && test "$(awk '/^CatalogueNote\? catalogueNote\(/,/^}/' website/content/flutter/catalogue_status_example.dart | grep -c '_ =>')" = "0" && for s in "Update could not be verified" "Free space could not be checked. The installed release stays available." "Update could not be saved. The installed release stays available." "This release is already installed" "Update paused while the catalogue is in use" "No earlier release is available" "That release is newer than the installed one" "That pack is not in this release" "That pack needs another pack first" "Another pack needs this one" "That pack is for a different release" "No release is installed yet"; do grep -qF "$s" website/src/components/app/catalogue-status-example.tsx || { echo "TSX missing: $s"; exit 1; }; done && (cd website && npx tsc --noEmit && npm run lint && npm run check) && grep -q "restoreRetryFocus" website/src/components/app/catalogue-status-example.tsx && grep -q 'label: "Retained detail"' website/src/components/app/catalogue-status-example.tsx && test "$(grep -c 'AppChoiceGroup label="Catalogue outcome" scroll' website/src/components/app/catalogue-status-example.tsx)" = "0" && grep -q "Retained or evicted detail" website/content/catalogue-paths.mdx && grep -q "If Retry had keyboard focus" website/content/catalogue-paths.mdx</automated>
  </verify>
  <done>
    The Dart switch has one explicit arm per reason with no wildcard; the table-driven test passes for every reason and fails when a reason lacks an expectation; the TSX type and function are exhaustive (tsc clean) and carry every lead; the mdx table lists the three new playground outcomes in playground order; the owner's markers (retry-focus code, "Retained detail" label, non-scrolling choice group, "Retained or evicted detail" row, keyboard-focus sentence) are all still present; the two-file commit exists; the TSX and mdx are still modified, unstaged and uncommitted (D-05, D-06, D-07).
  </done>
</task>

<task type="auto">
  <name>Task 3: Full verification, untouched-file audit and SUMMARY</name>
  <files>.planning/quick/261219-gam-phase-15-follow-up-wr-04-rollback-orderi/261219-gam-SUMMARY.md</files>
  <read_first>
    .planning/quick/261219-gam-phase-15-follow-up-wr-04-rollback-orderi/261219-gam-PLAN.md
    The two commits made by Task 1 and Task 2 (git log, git show --stat)
  </read_first>
  <action>
Run the repository verification named by the owner, from the repository root, and record each result (pass count, or failure with output):
1. `flutter test --no-pub test/features/catalog` (all catalogue tests, including the real killed-process recovery group).
2. `python3 -m unittest discover -s scripts -p 'test_catalogue*.py'`.
3. `node website/scripts/sync-source.mjs --check`.
4. From website/: `npx tsc --noEmit`, `npm run lint`, `npm run check`. Report `npm run build`, `npm run build:turbo` and the HTTP check as run or not run, with the reason (a dev server in use, or no production server), exactly as in Task 2.
5. `flutter analyze --no-pub` on every changed Dart file; report only new problems (pre-existing info-level lints stay).
If anything fails, fix the cause in the file that owns it (never edit a check, a hash or a vector to pass), amend nothing already committed without a new commit, and re-run the failing command.

Untouched-file audit (D-07): run `git status --short` and `git stash list`. website/content/catalogue-paths.mdx and website/src/components/app/catalogue-status-example.tsx must still show as modified in the working tree (leading space, not staged), neither may appear in `git show --stat` of either commit, and the stash list must be unchanged from its state before Task 1. Confirm `git log -2 --format=%B` ends each message with the Co-Authored-By line. Confirm no file under cloudflare/, no production URL and no Worker, R2 or D1 call was touched or made. Confirm no .planning file was committed.

Write the SUMMARY at .planning/quick/261219-gam-phase-15-follow-up-wr-04-rollback-orderi/261219-gam-SUMMARY.md (do not commit it). It must state: what changed for WR-04 and WR-08 with the two commit hashes; the decisions taken at the executor's discretion (wording of the reasons outside the owner's list, the middle-dot release phrase kept after the owner's two sentences, droppedCandidateId also set by the staged mode, the ordering check running before any download plus the post-staging guard, the skipped check when the active manifest is unreadable, the new `--created-at` build-fixture option); whether the smooth roll-in tests exposed any genuine break and what was fixed (or that none was found); each verification command with its real result and each one not run with the reason; and, in its own clearly marked paragraph, that website/content/catalogue-paths.mdx and website/src/components/app/catalogue-status-example.tsx REMAIN UNCOMMITTED (they carry the owner's earlier edits plus this task's additions) and were never staged, reverted or stashed, so the owner must review and commit them together, and that the committed Dart example and tests do not depend on them.
  </action>
  <verify>
    <automated>flutter test --no-pub test/features/catalog && python3 -m unittest discover -s scripts -p 'test_catalogue*.py' && node website/scripts/sync-source.mjs --check && ! git diff --quiet -- website/content/catalogue-paths.mdx && ! git diff --quiet -- website/src/components/app/catalogue-status-example.tsx && test -z "$(git diff --cached --name-only)" && test "$(git rev-list --count --all-match --grep='^fix(15): WR-0[48] ' --grep='Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>' e26492e..HEAD)" = "2" && test -z "$(git log e26492e..HEAD --name-only --format= -- website/content/catalogue-paths.mdx website/src/components/app/catalogue-status-example.tsx)"</automated>
  </verify>
  <done>
    All named verification commands have a recorded real result; both commits carry the required trailer and contain neither owner-dirty file; the two owner-dirty files are still modified-and-unstaged; the SUMMARY exists, is uncommitted, and states plainly which two files remain uncommitted.
  </done>
</task>

</tasks>

<threat_model>
## Trust Boundaries

| Boundary | Description |
|----------|-------------|
| release source (bucket) to installer | Manifest content, including `created_at` and the release id, comes from a remote source and is untrusted until hashed and decoded |
| installer to on-device release store | The installer writes the pointer file and release directories that the app reads on every launch |
| installer reason to user-facing note | A wrong note tells the person something false about their installed data (for example a Retry that cannot help) |

## STRIDE Threat Register

| Threat ID | Category | Component | Severity | Disposition | Mitigation Plan |
|-----------|----------|-----------|----------|-------------|-----------------|
| T-261219-01 | Tampering | `_rollback` mode 2 with a source that names a newer release | medium | mitigate | Ordering check on manifest `created_at` before any download or write, plus a post-staging guard that discards a staged release if the source moved between its two reads; both throw rollbackNotOlder; tests 2 and 4 of Task 1 prove nothing changes. Manifest integrity (hashes, length, schema, client range) is unchanged and still enforced by `_readBucketManifest` and `_install`. |
| T-261219-02 | Denial of service | Ordering check refusing a rollback away from a damaged active release | high | mitigate | The check is skipped when the active release's manifest is unreadable or there is no active release, so a damaged release can always be rolled away from; test 7 of Task 1 asserts it. |
| T-261219-03 | Tampering | Mode 1 silently un-recording a staged candidate | low | mitigate | The drop is deliberate (D-01) and now reported through droppedCandidateId; test 1 asserts the report and that the next read does not re-activate the rolled-away release. |
| T-261219-04 | Repudiation | A skewed or forged `created_at` on a source manifest | low | accept | `created_at` is an ordering hint supplied to the builder, not a trust anchor; integrity comes from the hash chain. A source that lies about time can at worst cause a refused rollback, which changes nothing. |
| T-261219-05 | Information disclosure | Release ids and times in exception messages | low | accept | They are public release metadata, not user data, and are not logged by this change. |
| T-261219-06 | Spoofing | A note that says "could not be verified" or offers Retry for a cause a retry cannot fix | low | mitigate | Exhaustive per-reason mapping with a table-driven test over every CatalogueInstallReason value. |
| T-261219-SC | Tampering | npm/pip/cargo installs | high | mitigate | This plan installs no package. No dependency is added, so the package-legitimacy gate has nothing to audit. |
</threat_model>

<verification>
- `flutter test --no-pub test/features/catalog` passes, including the new WR-04 group and the table-driven reason test.
- `python3 -m unittest discover -s scripts -p 'test_catalogue*.py'` passes, including the two new `--created-at` tests.
- `node website/scripts/sync-source.mjs --check` reports every copy matching the repository.
- From website/: `npx tsc --noEmit`, `npm run lint` and `npm run check` pass; the two builds and the HTTP check are reported as run or not run with the reason.
- The owner-dirty files: both still `M` in the working tree, neither staged nor in either commit, every owner marker still present.
- Both commits end with the Co-Authored-By trailer; no `.planning` file and nothing under cloudflare/ was committed or touched.
</verification>

<success_criteria>
- Rollback mode 1 reports the dropped candidate; mode 2 refuses a strictly newer release with rollbackNotOlder and changes nothing; equal and older releases are accepted; a damaged active release never blocks a rollback.
- A newer release replaces an unconfirmed candidate, and a rolled-away release id installs again.
- Both docs state the ordering rule and the dropped-candidate report.
- Every CatalogueInstallReason has an explicit note, the web example mirrors them, and the page table matches the playground.
- The two owner-edited website files are preserved and remain uncommitted; the SUMMARY says so.
</success_criteria>

<output>
Create `.planning/quick/261219-gam-phase-15-follow-up-wr-04-rollback-orderi/261219-gam-SUMMARY.md` when done (not committed by the executor).
</output>
