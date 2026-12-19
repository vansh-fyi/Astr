---
phase: 15-catalogue-artifacts-and-owned-caches
verified: 2026-12-19T12:00:00Z
status: gaps_found
score: 13/15 must-haves verified
covered_files:
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-01-PLAN.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-01-SUMMARY.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-02-PLAN.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-02-SUMMARY.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-03-PLAN.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-03-SUMMARY.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-04-PLAN.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-04-SUMMARY.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-05-PLAN.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-05-SUMMARY.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-06-PLAN.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-06-SUMMARY.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-07-PLAN.md"
  - ".planning/phases/15-catalogue-artifacts-and-owned-caches/15-07-SUMMARY.md"
  - "docs/catalogue-pack-format.md"
  - "lib/features/catalog/data/artifacts/catalogue_installer.dart"
  - "lib/features/catalog/data/artifacts/catalogue_manifest.dart"
  - "lib/features/catalog/data/artifacts/catalogue_release_reader.dart"
  - "lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart"
  - "lib/features/catalog/data/owned_cache/catalogue_recents_store.dart"
  - "lib/features/catalog/presentation/providers/catalogue_artifacts_provider.dart"
  - "lib/features/catalog/presentation/providers/catalogue_recents_provider.dart"
  - "scripts/catalogue_release.py"
  - "scripts/catalogue_release_pipeline.py"
  - "scripts/catalogue_release_publish.py"
  - "website/content/catalogue-paths.mdx"
  - "website/src/components/app/catalogue-status-example.tsx"
covered_digest: "v3:sha256:2ac13c6a05f3d1fff256f3617f1abd3bb1698b629036edbd7174e10139c10fc1"
behavior_unverified: 0
overrides_applied: 0
gaps:
  - truth: "Interrupted or corrupt publication/install/upgrade preserves the prior usable version and user metadata (ROADMAP SC2; plan 15-05 D-07/D-08)"
    status: partial
    reason: "Verified for the five install failures, SIGKILL at every persisted seam, rollback and fake-bucket publication. NOT held when active.json is present but unreadable (disk damage, or a pointer written by a newer app schema): _install swallows the decode error (before = null), writes a fresh pointer naming only the candidate, then calls _prune(), which reads the now-valid pointer and deletes every other release directory, including the one the damaged pointer used to name. recover() and prune() honour 'deletes no release while the pointer is unreadable'; _install does not. The same-id reinstall is also stuck on releaseConflict, and nothing repairs a damaged pointer. No test covers unreadable-pointer + install (review CR-01, traced independently in this run)."
    artifacts:
      - path: "lib/features/catalog/data/artifacts/catalogue_installer.dart"
        issue: "_install lines ~904-909 (catch -> before = null) and ~1003-1006 (_prune after writing a candidate-only pointer)"
    missing:
      - "In _install, distinguish 'no pointer' from 'pointer present but unreadable': refuse with a typed CatalogueInstallReason.storageFailed (or adopt without pruning) when the pointer is unreadable"
      - "A repair step in recover() (rebuild the pointer from a release directory whose manifest hash verifies) so a damaged pointer is not terminal"
      - "A killed/damaged-pointer test: corrupt active.json, run install, assert the prior release directory survives"
  - truth: "Cache/build/install documentation matches the implemented ownership and recovery boundaries (ROADMAP SC4, documentation half)"
    status: partial
    reason: "docs/catalogue-pack-format.md is internally stale. Its status line says 'Phase 15, plans 01 and 05' and its 'Pending expansion' list (named 'so that nothing above is read as shipped') still lists as pending: resumable build checkpoints/adapters/reconciliation (15-03), the publish rights guard, rollback rehearsal and dry-run (15-04), the Popular/Recents ledger and per-object payload caps (15-02/15-06), and installing a pack into an installed release (shipped as installPack, tested). All of these are built and tested. The ownership race half of SC4 is verified; only the doc-to-code agreement is off. Review IN-07 caught only the last bullet."
    artifacts:
      - path: "docs/catalogue-pack-format.md"
        issue: "Lines 3 and ~262-275: status line and Pending expansion list contradict shipped, tested code"
    missing:
      - "Update the status line and delete the shipped bullets from Pending expansion; keep only the genuinely pending items (compression, signatures, alias-index pack segment, cross-process pins/dir flush, device measurement, Phase 18 search, real source builds)"
deferred:
  - truth: "Physical-device capacity, free-space native calls, performance and release qualification"
    addressed_in: "Phase 20"
    evidence: "Phase 20 SC1/SC2: 'Physical Android and iOS end-to-end runs cover ... caches/migrations, ... interrupted downloads and rollback' and 'Named-device/build/network measurements meet predeclared ... budgets'. Also recorded in catalogue-pack-format.md Pending expansion (Phase 20)."
  - truth: "Popular and Recents consumed by a screen; retained-payload producers writing through the owned cache"
    addressed_in: "Phase 18 (and Phase 16 models)"
    evidence: "Phase 18 SC2: 'Bundled Popular metadata, cleared providers and bounded index portions merge by stable identity'; 15-CONTEXT: 'Not in this phase: search UI and alias search behaviour (Phase 18)'; 15-06-SUMMARY 'No production producer yet ... the producers arrive with Phase 16 models and Phase 18'."
behavior_unverified_items: []
coincidental_reliance_items: []
---

# Phase 15: Catalogue artifacts and owned caches - Verification Report

**Phase Goal:** Build recoverable catalogue/index artifacts and the agreed Popular/Recents lifecycle. (Existing-plan mapping D3 / D4)
**Requirements:** CAT-05, CAT-06
**Verified:** 2026-12-19
**Status:** gaps_found
**Re-verification:** No, initial verification

The phase delivers almost everything it claims, and the claims are backed by real, passing, behaviour-level tests (not just presence). One real data-loss path in the installer (CR-01) falsifies the "recoverable" word for one reachable state, and the format doc is stale about what shipped. Both are small, localized fixes.

## Goal Achievement

### Observable Truths

| # | Truth | Status | Evidence |
|---|-------|--------|----------|
| 1 | SC1: Permitted core/index/pack builds resume and reconcile declared coverage; versioned manifests carry identity/schema/hash info | VERIFIED | `scripts/catalogue_release_pipeline.py` (982 lines). Python tests: SourcePipeline (interrupted run resumes to exactly the clean outputs, edited checkpoint rebuilt, pin mismatch refused), Reconciliation (wrong count / wrong membership not acknowledged), CheckpointSeams (failure at every stage start resumes). Manifest carries release/schema/identity/normaliser versions, client bounds, inventory role/path/length/SHA-256, coverage (ManifestRules, FixtureBuild tests). Re-ran: 129 tests OK (1 skipped, the owner-gated real OpenNGC check). |
| 2 | SC2: Interrupted or corrupt publication/install/upgrade preserves the prior usable version and user metadata | FAILED (partial) | Held for: five install failures (`catalogue_release_test.dart` L1232-1297), SIGKILL at every seam via real child process (L1049-1136, pack install/remove L1136-1230), failed candidate keeps prior serving stale (L840), A to B to A and killed publish/rollback (Python FakeBucketRehearsal). NOT held with an unreadable active pointer: see Gap 1. |
| 3 | SC3: Popular and 40 distinct Recents survive restart and alias reopen; the 41st open evicts owned temporary payloads/calculations without deleting installed packs, saved references or discoverability | VERIFIED | `catalogue_recents_test.dart`: restart restores same token (L116), 41st evicts oldest leaving exactly 40 (L152), redirect/alias reopen promotes without duplicating, notes survive eviction (L485-564), eviction leaves installed index and notes alone (L1401). Production wiring confirmed: `object_detail_screen.dart` L120 begins a visit intent per route entry and settles it once the object is identified; `catalogueRecentsStoreProvider` opens real Hive boxes (`hive.dart`). Popular is bundled metadata only (`cataloguePopularProvider`). |
| 4 | SC4: In-flight eviction/update races cannot resurrect removed data | VERIFIED | Ownership token/generation (`isCurrent`, `_serial` commit boundary, store L549/690/710/717). Production in-memory consumers guard commits: `object_detail_notifier.dart` L116, `rise_set_provider.dart` L172, `visibility_graph_notifier.dart` L110, plus `invalidateWhenEvicted`. Tests: commit queued before eviction goes with its owner (L660), late write after reopen refused, deletion never completed is hidden then removed (L738). Update races: reader pinned to A keeps reading A while B confirms (release_test L1464), 100 concurrent reads during upgrade (L1503). |
| 5 | D-03: One Python-built fixture release round-trips through the Dart manifest decoder and production install/read providers with version, identities, lengths, coverage and hashes intact | VERIFIED | `release_test.dart` L391 invokes the real Python CLI, publishes to a local bucket, installs through production providers and reads the same ID and release. Shared vectors (`docs/data/catalogue-release-vectors.json`) consumed by both suites; `catalogue_identity_check.py --check` ok. |
| 6 | D-06: Installed canonical object readable with release provenance from versioned app-support storage and an atomic local pointer | VERIFIED | `catalogue_installer.dart` (1234 lines): same-volume staging, atomic rename, `_writePointer` temp+swap; test L430 "pointer written atomically and nothing left staged"; L448 reads seed-held identity and pack-only object. `catalogue_artifacts_provider.dart` resolves path_provider app support at the composition seam. |
| 7 | Offline first-run reads the bundled seed; a corrupt or incomplete candidate never becomes confirmed absence | VERIFIED | Tests L497 (nothing installed -> seed answers offline), L475 (outside coverage = missing coverage, never confirmed absence), L581-L680 (corrupt/truncated/mismatched refused before activation; damaged release -> `Availability.corrupt`, not confirmedAbsence, seed ids stay usable). Caveat: WR-01 (a raw `FileSystemException` can escape the reader in a read/prune race) and WR-03 (detail screen wording for a listed-but-pack-missing object) are real but narrow. |
| 8 | 15-02 D-09/D-10: Popular survives restart; newest 40 canonical Recents and generations restored from one valid ledger; explicit identified visit records one ID; Rebuild/Retry/query/dismissal-before-resolve/refresh record nothing; alias/redirect reopen promotes the existing entry | VERIFIED | `CatalogueVisitRecorder.begin/cancel/settle` in `catalogue_recents_provider.dart`; settles at most once, cancelled intent never settles, redirect resolution must be `RedirectFinal`. Store tests incl. older-sequence late visit never demotes (L194), malformed redirect chain leaves recent as it was (L452), no-redirects writes nothing (L463). |
| 9 | 15-03 D-01/D-04: Cleared pinned inputs and synthetic fixtures share one pipeline; each stage reuses valid checkpoints; rejected inputs quarantined/excluded with reconciliation | VERIFIED | Python: BrightStarAdapter, RowValidation (rows quarantined with stable key and reason, not dropped), ReleaseGates (undeclared quarantine/vanishing objects stop the release), SourceEligibility. Real-source test skipped (inputs absent): see human items. |
| 10 | 15-04 D-02/D-05: Dry-run output stays in a gitignored root stamped dry_run/uncleared and publish refuses it; A to B to A and interrupted C preserve effective pointer, attempted vs successful state distinct | VERIFIED | ScratchRoot/DryRun/ForbiddenManifestVariants (forged stamps, symlinks, location+stamp refusals), RightsGuardAtPublication, FakeBucketRehearsal (A->B->A, kill before/after pointer moves, status file truthful). `.catalogue-scratch` git-ignore asserted by test. |
| 11 | 15-05 D-07: All five install failures plus a real killed process at every persisted staging/activation seam preserve a usable release and user metadata | VERIFIED | `catalogue_crash_worker.dart` subprocess SIGKILL at each of the 11 seams; fresh process serves expected release, metadata exact, install then finishes. Subject to the unreadable-pointer exception in Gap 1, which is outside the enumerated seams. |
| 12 | 15-05 D-08: Prior bytes survive candidate validation and first successful core open; confirmation permits safe pruning with bounded disk overhead | VERIFIED | Tests L773 (A serves with its bytes until B opens), L874/L900/L916 (preflight, unknown space typed refusal, ENOSPC mid-file resumes), prune only after `confirmed`; pinned release outlives prune until last lease closes (L1464/L1488). |
| 13 | 15-06 D-09/D-10/D-11: Startup recovery removes orphan payloads/repairs interrupted eviction; every retained commit checks ownership generation at the serialized boundary; byte, interval and response bounds enforced (provisional) | VERIFIED | Tests L738/L776 (recovery), L660/L685 (commit boundary, stale inputs), L1008 (cap kept, +1 byte quarantined), L1102 (48 h kept, +1 min quarantined), L1121-1385 (query cache 32 responses / 24 KiB / 50 candidates / 5 min TTL). Numbers documented as unmeasured proposals (`catalogue-spec.md` L205). Caveat: no production code yet calls `putFetched/putCalculation/putPayload` (IN-01; summary 15-06 states this openly; deferred to Phases 16/18). |
| 14 | 15-07: Documentation renders source-backed offline and stale recovery outcomes agreeing with installed-release and owned-cache contracts | VERIFIED (committed state) | `catalogue_status_example_test.dart` builds real fixture releases via Python, installs via production providers, 10 outcomes; part of the passing suite. React `catalogue-status-example.tsx` and Dart `catalogue_status_example.dart` implement matching cases; `sync-source --check` ok (121 copies match). Uncommitted edits noted separately below. |
| 15 | 15-07: Evidence distinguishes fixture and local measured results from unavailable real inputs and deferred physical qualification | VERIFIED | `docs/catalogue-build-reproduction.md`, 15-07-SUMMARY "Deviations and pending evidence": OpenNGC test reports skipped, bright-star pin/G3 pending, bucket gate `partial`, measurements `not-measured`. Honest, not overstated. |

**Score:** 13/15 truths verified (0 present-but-behavior-unverified, 2 partial failures)

### Uncommitted working-tree state (noted separately)

`git status` shows two uncommitted website edits made after the last commit (`f8d0d90`): `website/content/catalogue-paths.mdx` and `website/src/components/app/catalogue-status-example.tsx`. They implement the 15-UI-REVIEW warnings (focus restoration after Retry via `restoreRetryFocus`/`useLayoutEffect`, wrapping choice group by dropping `scroll`, "Saved detail" to "Retained detail" label and table row). `npx tsc --noEmit` and `eslint` on the TSX are clean in this run. Not verified in a browser. Residual points:
- The label is now "Retained detail" but the in-card note remains "Detail saved on this device" in both TSX (L69) and Dart (L68) and in the widget test (L335/L339); label and pill use different words for one state (review IN-07).
- The `!object` branch now wraps `AppStatus` in a plain `<div ref>`, so it is no longer a direct child of `.app-stage.is-column`; needs a visual check at 1440 and 390 wide and at doubled type before commit.
- The Dart example was not given a matching focus contract (UI-REVIEW asked to mirror it "where applicable").
All verified claims in this report refer to committed state except where this paragraph says otherwise.

### Deferred Items

| # | Item | Addressed In | Evidence |
|---|------|-------------|----------|
| 1 | Physical-device measurement, native free-space calls on hardware, release qualification | Phase 20 | Phase 20 SC1/SC2 (caches/migrations, interrupted downloads, rollback; budgets on named devices) |
| 2 | Screen consumers of Popular/Recents; producers of retained payloads (`putFetched`, `putCalculation`) | Phase 18 (models Phase 16) | Phase 18 SC2 (bundled Popular merges); 15-CONTEXT scope exclusion; 15-06-SUMMARY "No production producer yet" |

### Required Artifacts

| Artifact | Expected | Status | Details |
|----------|----------|--------|---------|
| `scripts/catalogue_release.py` (742) | Build, verify, local publish | VERIFIED | Substantive; wired through tests and CLI; WR-07 looser than Dart reader |
| `scripts/catalogue_release_pipeline.py` (982) | Restartable source pipeline | VERIFIED | Substantive, tested |
| `scripts/catalogue_release_publish.py` (705) | Rights-guarded fake publication, rollback | VERIFIED | Substantive, tested; IN-05 dead branch |
| `lib/.../artifacts/catalogue_manifest.dart` (718) | Manifest decoder | VERIFIED | Shared vectors |
| `lib/.../artifacts/catalogue_installer.dart` (1234) | Staged install/rollback/recover | PARTIAL | CR-01 in `_install` |
| `lib/.../artifacts/catalogue_release_reader.dart` (1177) | Bounded reads | VERIFIED | WR-01/WR-02 error-containment gaps |
| `lib/.../providers/catalogue_artifacts_provider.dart` (66) | Install/read composition | VERIFIED | Wired into repository/lookup providers |
| `lib/.../owned_cache/catalogue_recents_store.dart` (776) | Ledger, ownership | VERIFIED | Wired via recorder to detail screen |
| `lib/.../owned_cache/catalogue_owned_cache.dart` (663) | Payload/calculation/query budgets | ORPHANED (payload API) | Unit-tested; payload write API has no production caller (deferred) |
| `lib/.../providers/catalogue_recents_provider.dart` (301) | Visit recorder, ownership guards | VERIFIED | Recorder and guards used by detail screen and 3 providers; recent-ID/Popular providers have no screen consumer yet (deferred to Phase 18) |
| `website/content/catalogue-paths.mdx`, `catalogue-status-example.tsx`, `flutter/catalogue_status_example.dart` | Source-backed examples | VERIFIED | Committed state; working-tree edits noted above |

### Key Link Verification

| From | To | Via | Status |
|------|----|-----|--------|
| Python builder | Dart installer/reader | Real CLI invocation in `release_test.dart` L391 | WIRED |
| Installer | Repository/lookup providers | `catalogue_artifacts_provider.dart` -> `catalog_repository_provider.dart`, `catalog_lookup_provider.dart` | WIRED |
| `ObjectDetailScreen` | `CatalogueVisitRecorder` -> `CatalogueRecentsStore` -> Hive | `_enter()/_settle()`, `hive.dart` boxes | WIRED |
| Detail/rise-set/visibility providers | Ownership guard | `captureOwnership` / `stillCurrent` / `invalidateWhenEvicted` | WIRED |
| Recents eviction | Owned payloads / query cache | `store.evictions` stream | WIRED in code; no production payload writer yet |
| Doc examples | Installed release provenance | `catalogue_status_example_test.dart` | WIRED |

### Data-Flow Trace (Level 4)

Release bytes flow from Python build to local bucket to staged install to reader to repository envelope with the release's own provenance (test L391, L448); Recents flow from route entry to settled visit to Hive ledger to restart restore (L116). Both FLOWING. The retained-payload path (putFetched to Hive to readPayload) is exercised only by tests, not by production data (deferred).

### Behavioral Spot-Checks

| Behavior | Command | Result | Status |
|----------|---------|--------|--------|
| Dart catalogue data suite (artifacts, owned cache, legacy, identity) | `flutter test --no-pub test/features/catalog/data test/features/catalog/domain/identity` | 381 passed, "All tests passed!" | PASS |
| Python release suite | `python3 -m unittest scripts/test_catalogue_release.py` | Ran 129, OK (skipped=1, owner-gated real-source) | PASS |
| Identity vectors | `python3 scripts/catalogue_identity_check.py --check` | ok | PASS |
| Source mirror sync | `node website/scripts/sync-source.mjs --check` | 121 copies match | PASS |
| Website typecheck/lint on uncommitted TSX | `npx tsc --noEmit`; `npx eslint src/components/app/catalogue-status-example.tsx` | clean | PASS |
| Orchestrator full regression (not re-run) | `flutter test --no-pub` | 2778 passed, 12 skipped, 0 failed (reported) | Reported |

Unreadable-pointer install was NOT executed (no test exists; adding one needs a source edit). It is established by code trace of `_install`, `_writePointer`, `_prune` (lines 640-663, 904-1010).

### Probe Execution

SKIPPED: the phase declares no `scripts/*/tests/probe-*.sh` probes; verification is by unittest/flutter test.

### Requirements Coverage

| Requirement | Source Plans | Description | Status | Evidence |
|-------------|-------------|-------------|--------|----------|
| CAT-05 | 15-01, 15-03, 15-04, 15-05, 15-07 | Restartable builds and versioned manifests produce permitted artifacts with integrity checks and coverage reconciliation; interrupted publication and upgrades preserve the last usable version | PARTIALLY SATISFIED | Builds, manifests, integrity, reconciliation, fake publication and upgrade/rollback all verified. "Preserve the last usable version" fails in the unreadable-pointer upgrade path (Gap 1). Real-source build and production publication are owner-gated and out of the plans' executed scope. |
| CAT-06 | 15-02, 15-06, 15-07 | Popular and at most 40 distinct opened Recents work across aliases and restart; the 41st open evicts owned temporary details/orbits/calculations without deleting installed packs, saved metadata or discoverability | SATISFIED | Truths 3, 4, 8, 13. Payload producers and Recents/Popular screens are later-phase work, and the gap is stated honestly in 15-06-SUMMARY. |

No orphaned requirements: REQUIREMENTS.md maps only CAT-05 and CAT-06 to Phase 15, and both appear in plan frontmatter (CAT-05: 01, 03, 04, 05, 07; CAT-06: 02, 06, 07). Bookkeeping to fix after this report: REQUIREMENTS.md still shows both "Pending"/unchecked, and ROADMAP.md shows "Plans: 0/7 complete" with 15-07 unchecked, though 15-07-SUMMARY is `status: complete`.

### Classification of the 15-07-SUMMARY pending evidence

| Pending item | Classification | Reason |
|--------------|----------------|--------|
| Real OpenNGC / bright-star inputs and gate G3 | Human/owner-gated verification item, not a gap | 15-VALIDATION "Manual-only verifications" says to record exact pins and gates for unavailable samples; no plan must_have requires a real-source build; Python test skips visibly, not silently passes. Roadmap SC1 is met by fixtures plus the same pipeline. Closing it needs owner-supplied pinned inputs. |
| Production publication, bucket range/cache test, kill-switch rehearsal | Not a gap; explicit non-goal | 15-04 D-02 builds a *fake* bucket and refuses dry-run/uncleared artifacts; no plan promises production. D0 stays open per CAT-01 (owner-accepted deferral). Must not be run casually: per project memory the Worker `/health` scans 37.5M D1 rows. |
| Physical-device performance and release qualification | Deferred to Phase 20 | Matches Phase 20 SC1/SC2 text. |
| Android Kotlin free-space handler unbuilt on this host | Human-verification item | `MainActivity.kt` (`StatFs(path).availableBytes`) and iOS `AppDelegate.swift` were never compiled in this run; Dart side is tested only against a mocked channel (L1010). Falls under Phase 20 native-dependent checks but should be compiled once before then. |

### Anti-Patterns Found

| File | Line | Pattern | Severity | Impact |
|------|------|---------|----------|--------|
| `catalogue_installer.dart` | ~904-909, 1003-1006 | Swallowed pointer decode error then prune | BLOCKER (Gap 1) | Prior release deleted when pointer unreadable |
| `docs/catalogue-pack-format.md` | 3, ~262-275 | Stale "pending" list contradicts shipped code | WARNING (Gap 2) | Doc under-claims |
| `catalogue_release_reader.dart` | 413-443 (WR-01) | Unguarded `openSync/readSync`, raw `FileSystemException` escapes `getObjectData/resolveId/resolveAlias` | WARNING | Narrow race violates "unreadable is never a miss, falls back to seed" |
| `catalogue_release_reader.dart` | 1065 (WR-02) | `ObjectFamily.values.byName` throws `ArgumentError` for an unknown family | WARNING | Forward-compat manifest crashes alias lookup |
| `object_detail_screen.dart` | 175-180 (WR-03) | "Not in the bundled catalogue" shown for a listed object whose pack is missing | WARNING | Misleading copy; contradicts pack-format doc |
| `catalogue_installer.dart` | 716-746 (WR-04) | Rollback drops a staged candidate silently; "older" release not checked older | WARNING | Mislabelled roll-forward |
| `catalogue_installer.dart` | 835, 848, 891 (WR-05) | Pack install/remove throw raw `FileSystemException` | WARNING | UI cannot classify |
| `catalogue_owned_cache.dart` | 339-342 (WR-06) | `putFetched` has no inputs-current guard | WARNING | Late older payload can replace newer; no production caller yet |
| `scripts/catalogue_release.py` | 583-615, 202-214 (WR-07) | `verify_release`/`_coverage_ok` weaker than Dart reader (confirmed by reading) | WARNING | Python can publish what devices refuse; fails safe on device |
| `catalogue_status_example` (Dart/TSX) | 52-59 / 59-66 (WR-08) | Unmapped install reasons all say "could not be verified" with Retry | WARNING | Misleading for `spaceUnknown`, `releaseConflict` |
| Debt markers | - | TBD/FIXME/XXX/TODO/HACK scan across phase source | none found | clean |

Judgement on the review versus the goal: only CR-01 undermines "recoverable", and it does so only in the unreadable-pointer state. WR-01 to WR-08 and IN-01 to IN-07 are containment, copy and doc defects that fail safe or are cosmetic; none falsify a must-have. The review dispositions (all 16 "open") still need triage.

### Human Verification Required

1. **Compile and run the native free-space handlers**
   **Test:** Build Android (Kotlin `MainActivity.kt` free-space channel) and iOS (`AppDelegate.swift`); call the channel on a device or emulator.
   **Expected:** Returns a plausible known byte count; install preflight refuses when below budget. iOS count includes purgeable space (IN-06).
   **Why human:** No Android/iOS toolchain run on this host; only a mocked channel is tested.
2. **Real-source build and gate G3**
   **Test:** Supply pinned OpenNGC files and the selected bright-star CSV under `/tmp/astr-d0`; run the commands in `docs/catalogue-build-reproduction.md`.
   **Expected:** The skipped real-source test passes, counts reconcile with the declared membership, G3 decision recorded.
   **Why human:** Owner-authorised inputs and a rights decision.
3. **Browser check of the uncommitted website edits**
   **Test:** Open `/catalogue-paths#recovery` at 1440, 390 and 390 with doubled type; Tab to Retry, press Space.
   **Expected:** Focus returns to Retry; all ten outcomes visible via the wrapping group; the `!object` Status is not resized by the new wrapper div; label and pill wording agree.
   **Why human:** Visual and keyboard behaviour; the edits are uncommitted and not browser-verified in this run.
4. **Production bucket range/cache test (owner decision)**
   **Test:** Not to be run without the owner. Production publication and the D0 bucket gate are separate from this phase.
   **Why human:** Cost and operational risk (Worker/R2/D1); no endpoint was called in this run.

### Gaps Summary

Two gaps, both small, neither requiring replanning of the phase's architecture:

1. **CR-01 (functional, blocks "recoverable").** `_install` treats an unreadable active pointer as "nothing installed", writes a candidate-only pointer and prunes, deleting the previous release; reinstalling the same release id is stuck on `releaseConflict`. The fix is to refuse (typed `storageFailed`) or adopt without pruning when the pointer is unreadable, plus a pointer-repair step in `recover()` and one test. This contradicts the installer's own documented invariant ("deletes no release at all while the pointer is unreadable") and ROADMAP SC2.
2. **Stale `docs/catalogue-pack-format.md`** (documentation half of SC4): status line and "Pending expansion" list name shipped, tested capabilities as pending.

Everything else in the phase goal checks out against the code and against passing behavioural tests, including the real killed-process recovery harness, the build/resume/reconcile pipeline, rights-guarded fake publication and rollback, the Recents ledger with the 40/41 eviction and alias/redirect behaviour, and ownership-guarded commits wired into the real detail providers. Open items that are not gaps: real-source build, production publication and device qualification (human/owner-gated or deferred to Phase 20), and the absence of production payload producers and Popular/Recents screens (deferred to Phases 16/18, openly stated in 15-06-SUMMARY).

Because the project's verify-work rule is "implement in-scope fixes directly in this session with no separate fix-planning cycle", both gaps are suited to a direct fix followed by a targeted re-run of `flutter test --no-pub test/features/catalog/data/artifacts` rather than a new plan.

---

_Verified: 2026-12-19_
_Verifier: Claude (gsd-verifier)_
