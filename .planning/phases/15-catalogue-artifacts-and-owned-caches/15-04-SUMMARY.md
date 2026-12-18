---
phase: 15-catalogue-artifacts-and-owned-caches
plan: "04"
subsystem: catalogue
tags: [catalogue, publication, rights-guard, fake-bucket, rollback, crash-recovery, dry-run, scratch, python]

requires:
  - phase: 15-catalogue-artifacts-and-owned-caches
    provides: "plan 03 pipeline, reconciliation.json (acknowledged, manifest_sha256) and source stamps carrying cleared, fixture and dry_run"
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: "source rights matrix (docs/data/catalogue-source-matrix.json)"
provides:
  - "scripts/catalogue_release_publish.py: rights guard, fake-bucket publish and rollback with a writer lock, intent record and status, scratch dry runs"
  - "CLI commands publish-local (guarded), rollback-local, bucket-status and dry-run on scripts/catalogue_release.py"
  - "Gitignored .catalogue-scratch/ root and aggregate-only scale metrics"
affects: [15-07, phase-20-release-qualification]

plan_head_before: 78ec5cf6f11a3e213717f6f1aedb82931d955eb0
plan_head_after: bff36bcab6dfc26212c015e12a284c052cb5710d

actuals:
  tokens: 24300
  tasks: 2
  commits: 3

tech-stack:
  added: []
  patterns:
    - "The rights guard reads the source matrix itself; manifest cleared/fixture/dry_run/publishable fields are claims to check, never evidence"
    - "The pointer is authoritative; a pure reconcile function derives status from pointer plus intent record and is shared by recovery, the status view and the success path"
    - "Writer serialisation by an OS advisory file lock, dropped by the kernel when the holder dies"
    - "Kill tests use a real child process and os._exit at each persisted seam"
    - "Dry-run output under a git-ignored root with a .dry-run marker beside the release, refused by location as well as by stamp"

key-files:
  created:
    - scripts/catalogue_release_publish.py
  modified:
    - scripts/catalogue_release.py
    - scripts/test_catalogue_release.py
    - docs/catalogue-build-reproduction.md
    - .gitignore

key-decisions:
  - "Fixture exemption is exact equality with the synthetic fixture registry entry, and only while the matrix has no source of that id; a fixture stamp on any other source gets nothing"
  - "pointer.json keeps its format so the Dart installer is untouched; status, intent and lock are separate bucket files"
  - "last_success names the newest operation (publish or rollback) that made the current pointer; a rollback is an attempt like a publish, with the op recorded"
  - "Nothing deletes a release and there is no pruning: active and previous always stay on disk; a hosting prune policy needs a measured storage ceiling"
  - "Real-source releases need the pipeline's reconciliation.json, acknowledged, with no problems and bound to the exact manifest hash"
  - "Dry-run sample contract is generic (a six-column CSV) and adopts no catalogue, adds no pipeline adapter"

requirements-completed: ["CAT-05"]

coverage:
  - id: D1
    description: "A release with any uncleared, dry-run, forged-fixture, unknown, off-route, mismatched-terms or licence-chain-flagged source, or no acknowledged reconciliation for its exact manifest, is refused before the bucket (or its lock) is touched"
    requirement: "CAT-05"
    verification:
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#RightsGuardAtPublication"
        status: pass
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#ForbiddenManifestVariants"
        status: pass
    human_judgment: false
  - id: D2
    description: "A to B to A restores the exact pointer bytes of A, keeps both releases verified and records previous, last attempted and last successful separately"
    requirement: "CAT-05"
    verification:
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#FakeBucketRehearsal.test_a_to_b_back_to_a_keeps_both_releases_and_the_pointer_follows"
        status: pass
    human_judgment: false
  - id: D3
    description: "A real process killed at each of 8 publication seams and 5 rollback seams leaves a served, verified release; status is stale and interrupted before the pointer moves and completed from the pointer after it, matched by release and attempt"
    requirement: "CAT-05"
    verification:
      - kind: integration
        ref: "python3 -m unittest scripts/test_catalogue_release.py#FakeBucketRehearsal"
        status: pass
    human_judgment: false
  - id: D4
    description: "Failed copy verification, an upstream build failure, a second writer, a different release under an existing id, a damaged rollback target and a bucket from before status files are each handled without losing the last good release"
    requirement: "CAT-05"
    verification:
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#FakeBucketRehearsal"
        status: pass
    human_judgment: false
  - id: D5
    description: "A dry run writes only under the gitignored scratch root, after checking git ignore, symlinks and traversal, stamps every manifest dry_run and uncleared, leaves git status clean, and records aggregate metrics only"
    requirement: "CAT-05"
    verification:
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#ScratchRoot"
        status: pass
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#DryRun"
        status: pass
      - kind: command
        ref: "git check-ignore .catalogue-scratch/fixture/manifest.json"
        status: pass
    human_judgment: false
  - id: D6
    description: "A real source-built release, from owner-staged pinned inputs, passes the publication guard and an acknowledged reconciliation"
    requirement: "CAT-05"
    verification: []
    human_judgment: true
    rationale: "No real source has been built (the owner has not staged the pinned inputs), so the guard has accepted a matrix-cleared release only with synthetic data. Recorded in .planning/WINDOWS.md as an unrun verification."

duration: 11min
completed: 2026-12-18
status: complete
---

# Phase 15 Plan 04: Source rights, dry-run isolation and fake rollback Summary

**A publication guard that reads the source matrix itself refuses any uncleared, dry-run, forged or unreconciled release before touching a local fake bucket, which now survives a real process kill at every one of 13 persisted seams with the last good release still served, and dry runs measure scale only inside a gitignored scratch root.**

## Performance

- **Duration:** about 11 min, measured from the creation of the commit ledger file to the last task commit. Reading the plan, summaries and code before that is not included.
- **Completed:** 2026-12-18
- **Tasks:** 2 (one tracer, one TDD)
- **Files:** 1 created, 4 modified (plus this SUMMARY)

## Accomplishments

- **Rights guard.** `publish_local` verifies the release, refuses a scratch location, then judges every source in the manifest against the matrix: known, cleared, a built route (`core` or `static-blocks`), no unresolved licence chain, established obligations, the matrix's own release, exact licence and exact attribution, and a stamp saying `cleared: true, fixture: false, dry_run: false`. Stamps are checked even for a source the matrix does not know. Only an exact copy of the synthetic fixture entry is exempt, and only while the matrix has no source of that id. A non-fixture release also needs the pipeline's `reconciliation.json`: acknowledged, no problems, same release id, same `manifest.json` hash. A refusal leaves the bucket tree byte-identical, and a refused first publish does not even create the bucket.
- **Fake bucket.** Publishing takes an OS file lock, recovers, writes an `intent.json` and a `started` status, copies to `releases/.<id>.partial`, verifies the copy against its own manifest, renames it into place, replaces `pointer.json` atomically, then records the outcome and clears the intent. `status.json` carries `active`, `previous`, `last_attempt` and `last_success` separately plus `stale`. `rollback-local` re-verifies the previous release whole, switches the pointer, and keeps the release switched away from as the new previous. Nothing deletes a release.
- **Recovery by pointer.** One pure function derives the status from the pointer, the stored status and the intent record. A pointer naming the intent's release and manifest hash means the attempt finished; otherwise it is recorded as interrupted and the status is stale. Recovery on the next write, the read-only `bucket-status`, and the success path all use it, so a half-finished attempt can never be read two ways. A bucket with a pointer but no status file (written before this plan) is adopted.
- **Dry runs.** `dry-run` reads a six-column local CSV or generates deterministic synthetic rows, builds a release under `.catalogue-scratch/<name>/release`, stamps it `dry_run`, uncleared, `publishable: false`, and writes `metrics.json` with counts, bytes and elapsed seconds only. The root is checked with `git check-ignore`, rejected if a symlink, and run names are one plain segment. `--replace` removes only a directory carrying its own `.dry-run` marker. The guard refuses such a release by location even when its stamps are forged to say cleared.
- **Latent bug found and fixed.** Running `catalogue_release.py` as a script loaded the module twice, so pipeline errors were a different `ReleaseError` class that `main` could not catch and `run` printed a traceback. The entry point now runs the imported module; a test checks `run` with a missing input exits 1 with `refused: input_missing`.

## Task Commits

1. **Task 1 (tracer): rehearse permission-checked fake publication and rollback** - `34cc031` (feat)
2. **Task 2 (TDD) RED: failing tests for scratch dry runs and forbidden manifest variants** - `cac9fd9` (test)
3. **Task 2 (TDD) GREEN: measure scale in a gitignored scratch root and refuse dry-run artifacts** - `bff36bc` (feat)

No REFACTOR commit: nothing needed cleaning after GREEN.

Tracer gate: after Task 1 the full `python3 -m unittest scripts/test_catalogue_release.py` (104 tests), the wider Python suite and `flutter test --no-pub test/features/catalog/data/artifacts` (60 tests) passed end to end, so expansion proceeded.

## Task reporting: specification, implementation, mirrors, tests, evidence

| Category | Task 1 | Task 2 |
| --- | --- | --- |
| Specification / API | `docs/catalogue-spec.md` sections 7 (publish immutable files first, then switch the pointer; keep a previous release; record last attempted and last successful separately) and 8; `docs/catalogue-build-reproduction.md` "Publishing to a fake bucket" | Same sections; D-02 in `15-CONTEXT.md`; `docs/catalogue-build-reproduction.md` "Scratch dry runs" |
| Implementation | `scripts/catalogue_release_publish.py` (guard, bucket, rollback, recovery); `scripts/catalogue_release.py` (`publish_local` wrapper, `rollback-local`, `bucket-status`, `--reconciliation`, entry-point fix) | Same module (`scratch_root`, `dry_run`, `read_samples`); `catalogue_release.py` (`dry-run`); `.gitignore` (`/.catalogue-scratch/`) |
| Reference | `scripts/catalogue_release_pipeline.py` (`read_matrix`, `release_cleared`, `BUILDABLE_ROUTES`, `RECONCILIATION_FORMAT`); `docs/data/catalogue-source-matrix.json` (rights source of record, read independently of manifests); `lib/features/catalog/data/artifacts/catalogue_installer.dart` (consumes the unchanged pointer format) | Same; `pipeline.fixture_id` range convention (`1FXT`) |
| Source mirrors | Not applicable: no website or Flutter design-system file changed, so there is no `content/flutter` mirror to sync | Not applicable, same reason |
| Tests | `scripts/test_catalogue_release.py`: `RightsGuardAtPublication` (9), `FakeBucketRehearsal` (12), `BucketCommandLine` (3) | `ScratchRoot` (6), `DryRun` (8), `ForbiddenManifestVariants` (11) |
| Handoff evidence | Commands and results under Verification | Same |

Inapplicable categories: website docs and screenshots (no UI or website change); the Flutter app (no `lib/` file changed).

## TDD gate (Task 2)

- **RED:** `cac9fd9`. `NO_COLOR=1 python3 -m unittest scripts.test_catalogue_release` ran 129 tests: 112 passed, 16 failing tests (33 failures counting subtests), 0 errors, 1 skipped. Target `ScratchRoot.test_git_ignores_the_scratch_root_of_this_repository` failed on `assertEqual(result.returncode, 0)` with `1 != 0`. `gsd_run check tdd-red-evidence` returned `RED_EVIDENCE_OK` / `target_test_failed`. Semantic assessment: the target ran and failed on the planned assertion (the repository's `.gitignore` had no scratch entry); the other failures are assertions with the message `publication.dry_run does not exist yet` or on the missing ignore rule, not syntax, import or fixture faults. The guard variants in `ForbiddenManifestVariants` that exercise Task 1's rights guard (forged dry-run flag, uncleared stamp, mixed sources, licence chain, terms, live-only route, edited manifest) passed at RED as regression guards on the tracer; only the two that need a scratch location failed. The evidence record is `.planning/phases/15-catalogue-artifacts-and-owned-caches/15-04-red-evidence.json` (unstaged).
- **GREEN:** `bff36bc`. 129 tests pass, 1 skipped (the real-source evidence test).
- **REFACTOR:** none.

## Verification

| Command | Result |
| --- | --- |
| `python3 -m unittest scripts/test_catalogue_release.py` | 129 tests, OK, 1 skipped (`RealSourceEvidence`: pinned OpenNGC not staged) |
| `git check-ignore .catalogue-scratch/fixture/manifest.json` | exit 0, matched by `.gitignore:231:/.catalogue-scratch/` |
| `python3 -m unittest discover -s scripts -p 'test_catalogue*.py'` | 167 tests, OK, 1 skipped |
| `flutter test --no-pub test/features/catalog/data/artifacts` | 60 tests, all passed (Dart still publishes and reads a fixture release through the guarded CLI) |
| `python3 scripts/catalogue_identity_check.py --check` | ok |
| `python3 scripts/catalogue_matrix_check.py --check` | ok |
| Mutation spot checks | Removing the intent-completion rule, the stamp checks, the writer-lock error, the rights call, the symlink check, the marker check, the dry-run stamp or the git-ignore check each made at least one test fail; the file was restored from a copy afterwards |
| Real dry runs (synthetic rows) | 10,000 rows: 4,661,051 stored bytes, 0.166 s total; 100,000 rows: 47,315,151 bytes, 1.883 s total (recorded in the docs as aggregates, labelled not source evidence); the output directory was deleted afterwards and `git status` showed nothing new |
| `publish-local` of a dry-run release | refused: `dry_run_artifact`, bucket not created |

Not run, with reasons: Flutter analysis (no Dart or `lib/` file changed); website checks and screenshots (no website change); any real OpenNGC or bright-star build and so any real-source release through the guard (the owner has not staged the inputs); any call to the production Worker, R2 or D1 (forbidden this phase, and nothing here can make one); a dry run from a real lawfully supplied sample (none supplied; only synthetic rows and a three-row test CSV ran); non-POSIX locking.

## Decisions Made

See `key-decisions`. Two worth restating: the guard treats every manifest field as a claim and the matrix as the only evidence, and `pointer.json` stays byte-compatible so the Dart installer needed no change.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Script entry point loaded a second `ReleaseError` class**
- **Found during:** Task 1 (checking how a pipeline failure reaches the command line)
- **Issue:** `python3 scripts/catalogue_release.py run` with a missing input printed a traceback instead of `refused: ...`, because the pipeline imports the file by name while it runs as `__main__`.
- **Fix:** the `__main__` block imports `catalogue_release` and runs its `main`. Test: `BucketCommandLine.test_a_pipeline_failure_is_a_refusal_not_a_traceback`.
- **Commit:** `34cc031`

**2. [Rule 2 - Missing critical] Stamp problems were skipped for unknown sources**
- **Found during:** Task 2 GREEN
- **Issue:** the first guard `continue`d on a source missing from the matrix, so a forged `dry_run` flag on an unknown source reported only `source_unknown`.
- **Fix:** stamp checks run for every source; matrix checks run only when a row exists. Order keeps `source_unknown` first.
- **Commit:** `bff36bc`

**3. [Rule 1 - Bug] Three test expectations of mine were wrong**
- **Found during:** Task 2 (two before the RED commit, two after)
- **Issue:** a release id containing a space, a blank-attribution case the builder itself refuses, a final `iterdir` on a scratch root that may not exist, and a byte-identity comparison across two run names whose release ids differ.
- **Fix:** corrected the tests to the specified behaviour; no implementation was bent to a wrong test.
- **Commit:** `cac9fd9`, `bff36bc`

**4. [Rule 3 - Blocking] `.gitignore` edit and the gitignored docs file**
- `docs/catalogue-build-reproduction.md` is gitignored by the `docs/*` allowlist but already tracked from plan 03, so a plain `git add` sufficed. `.gitignore` itself was edited only to add `/.catalogue-scratch/`, as the plan lists.

**Total deviations:** 4 (2 bugs, 1 missing-critical, 1 blocking). **Impact:** none on scope.

### Plan-vs-instruction notes (not code deviations)

- The plan's `<output>` and `AGENTS.md` say to keep the SUMMARY unstaged and never stage `.planning`; the dispatch requires the SUMMARY to be committed. As in plans 01 to 05, only the SUMMARY is committed. `STATE.md`, `ROADMAP.md` and `WINDOWS.md` carry unrelated uncommitted owner edits, so they were updated in the working tree through the SDK and not staged. The RED-evidence JSON is left untracked.
- The plan names "transitive source IDs" and "release pins". The manifest has one release-wide source list and no per-pack source mapping, so every pack inherits the whole list, and a matrix-flagged unresolved licence chain stands for an uncleared upstream. The only release pin the guard can check on a manifest is the matrix's `release` string; the file pins themselves are checked by the pipeline's `fetch` stage. If a later manifest version adds per-pack sources, the guard needs a per-pack check.
- The plan says the fake bucket should "retain active and previous known-good". The implementation guarantees both stay on disk by never deleting anything. No automatic pruning was added because the Dart installer tests publish several releases into one bucket and may read older ones, and a storage ceiling is unmeasured.

## Known Stubs

None.

## Threat Flags

None. No network endpoint, credential path, schema or package was added. The scripts write only inside a directory carrying the fake-bucket marker or inside the gitignored scratch root, and T-15-07 and T-15-08 are mitigated by the rights guard, the kill-tested pointer protocol and the scratch checks.

## Issues Encountered

None blocking. The full catalogue Python suite passes; the single skipped test is the owner-gated real-source check from plan 03.

## Next Phase Readiness

Ready for plan 15-07. Still open for the owner: stage the pinned OpenNGC files and approve a declared coverage so a real release can reach the guard (recorded in `.planning/WINDOWS.md` as an unrun verification), and supply a lawful local sample if a real-shape scale measurement is wanted. A hosting step would still need a prune policy, R2's own consistency model and non-POSIX locking, none of which a local fake bucket can show.

## Self-Check: PASSED

Created file `scripts/catalogue_release_publish.py` exists; commits `34cc031`, `cac9fd9` and `bff36bc` are ancestors of HEAD; `git rev-list --count 78ec5cf..HEAD` returned 3 at SUMMARY time; the RED, GREEN commit order was confirmed with `git log --grep`.
