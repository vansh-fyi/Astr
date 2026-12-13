---
phase: quick-261213-dkr
plan: 01
type: execute
wave: 1
depends_on: []
files_modified:
  - scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt
  - scripts/frozen/README.md
  - .gitattributes
  - scripts/test_frozen_snapshot.py
  - scripts/test_verdict_prereg.py
  - scripts/test_calibration_before_after.py
  - scripts/calibration_research_note.md
  - docs/calibration_before_after.md
autonomous: true
requirements:
  - QUICK-261213-dkr
estimate:
  tokens: 70000
  raw_tokens: 70000
  tasks: 3
  confidence: low
must_haves:
  truths:
    - "The two preregistered hashes that describe the uncalibrated model (scripts/astr_sky.py 3da19d3a..., test/fixtures/astr_sky_model.vectors.json 59a3b391...) are proved from committed files only: the snapshot scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt and the existing test/fixtures/astr_sky_model.uncalibrated.vectors.json, through the UNCHANGED verify_model_unchanged in scripts/verdict_prereg.py, called against a temporary root. No git object lookup, no checkout of the base commit."
    - "The snapshot is byte-identical to the blob at commit 50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6 and its sha256 equals the value recorded in docs/data/verdict/preregistration.json for scripts/astr_sky.py, asserted before the commit and by a test afterwards."
    - "A missing snapshot, a missing uncalibrated vectors copy, or a snapshot whose hash differs is a hard test FAILURE, never a skip; the tests prove that failure mode on throwaway copies."
    - "scripts/astr_zone.py and docs/data/natural/natural-term-decisions.json are still asserted against their preregistered hashes on the live tree (the existing test is kept, unedited)."
    - "The snapshot cannot be imported and cannot shadow the live astr_sky module: it is not a .py file, scripts/frozen has no __init__.py, scripts/frozen is on no sys.path, and a test fails if any file other than a test (or a listed frozen-study reproduction path, empty today) references scripts/frozen."
    - "In a history-less copy of the repository (one commit, no original history) the two rewritten tests and every test in scripts/test_frozen_snapshot.py pass."
    - "scripts/calibration_research_note.md and docs/calibration_before_after.md describe reproducing the frozen studies from the snapshot (copy it into a throwaway root as scripts/astr_sky.py) as well as from commit 50784cd, and state that history may not survive a squash merge and which checks then still refuse."
    - "No frozen artifact, model, vector, app or website file changes. No network."
  artifacts:
    - path: "scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt"
      provides: "byte-identical snapshot of git show 50784cd:scripts/astr_sky.py (14340 bytes, no header)"
      contains: "sha256 3da19d3aa8519bf46cc91f2f21b04be6a8c66a332617f7a0d1dd5640d8c5c926"
    - path: "scripts/frozen/README.md"
      provides: "states the folder is frozen, not live, never imported by the app or any live code"
    - path: "scripts/test_frozen_snapshot.py"
      provides: "assemble_uncalibrated_root helper, snapshot hash and hygiene tests, hard-fail tests, import-guard scan and its tests"
    - path: "scripts/test_verdict_prereg.py"
      provides: "calibrated-files test re-expressed on the snapshot and the uncalibrated vectors, no git object lookup"
    - path: "scripts/test_calibration_before_after.py"
      provides: "FrozenFileTests re-expressed without git: guard proof on the full preregistered model set plus a pinned sha256 table for the twelve frozen files"
  key_links:
    - from: "scripts/test_verdict_prereg.py and scripts/test_calibration_before_after.py"
      to: "scripts/test_frozen_snapshot.py assemble_uncalibrated_root"
      via: "a temporary root holding scripts/astr_sky.py (snapshot bytes) and test/fixtures/astr_sky_model.vectors.json (uncalibrated vectors bytes)"
    - from: "assemble_uncalibrated_root output"
      to: "verdict_prereg.verify_model_unchanged (unchanged)"
      via: "document from docs/data/verdict/preregistration.json, files list restricted with the existing only() helper"
---

<objective>
Make the frozen-model hash tests independent of git history by committing a byte-identical snapshot of the uncalibrated
sky model and re-expressing the two git-dependent tests on it. This is test, snapshot and documentation work only.

Purpose: scripts/test_verdict_prereg.py (the calibrated-files test) and scripts/test_calibration_before_after.py
(FrozenFileTests) currently read git objects at commit 50784cd. A squash merge, rebase or shallow clone makes that commit
unreachable and both go red, although nothing frozen has changed. The snapshot keeps the preregistered model bytes
provable from the committed tree alone.

Output: scripts/frozen/ (snapshot + README), scripts/test_frozen_snapshot.py, two rewritten tests, two updated
reproduction docs, one .gitattributes line.

Owner brief: this plan implements the owner-approved description of quick task 261213-dkr verbatim; there is no
CONTEXT.md. Items are numbered B-01 to B-14 for traceability.

Coverage audit (GOAL, REQ, RESEARCH, CONTEXT):

| Source | Item | Covered by |
|---|---|---|
| GOAL | hash tests independent of git history | Tasks 1, 2 (history-less proof in Task 3 gate) |
| REQ | QUICK-261213-dkr | all tasks |
| RESEARCH | none (no RESEARCH.md for a quick task) | n/a |
| CONTEXT B-01 | byte-identical snapshot of git show 50784cd:scripts/astr_sky.py under scripts/frozen/, sha256 3da19d3a, equal to the preregistered value | Task 1 |
| CONTEXT B-02 | README in the same folder: frozen, not live, never imported | Task 1 |
| CONTEXT B-03 | no header in the snapshot (hash) | Task 1 (created by shell redirection, size and hash asserted) |
| CONTEXT B-04 | name cannot shadow astr_sky; nothing importable by accident, nothing on sys.path | Task 1 (name, non-.py suffix, hygiene tests) |
| CONTEXT B-05 | rewrite the BASE-blob test in scripts/test_verdict_prereg.py through the unchanged guard on a temp root | Task 2 |
| CONTEXT B-06 | rewrite the FrozenFileTests git tests in scripts/test_calibration_before_after.py the same way | Task 2 |
| CONTEXT B-07 | keep live-tree assertions for astr_zone.py and natural-term-decisions.json | Task 2 (existing test kept, unedited) |
| CONTEXT B-08 | hard FAIL, never skip, if snapshot missing or hash differs | Task 1 (helper + tests), Task 2 |
| CONTEXT B-09 | test that fails if any file other than tests and the frozen-study reproduction path imports from scripts/frozen | Task 1 |
| CONTEXT B-10 | update scripts/calibration_research_note.md and docs/calibration_before_after.md: reproduce from the snapshot and from 50784cd, squash note | Task 3 |
| CONTEXT B-11 | never edit a frozen artifact; no model, vector, app or website change; no network | Tasks 1-3 (final diff gate) |
| CONTEXT B-12 | never stage .planning/state.json; scripts/frozen not git-ignored | Tasks 1-3 (explicit paths, check-ignore) |
| CONTEXT B-13 | run every scripts/test_*.py and node website/scripts/sync-source.mjs --check, report any red test | Task 3 |
| CONTEXT B-14 | guard satisfiable without editing a frozen file, else STOP | Verified during planning: satisfiable, no design conflict |

Design conflict check (B-14), done while planning: verify_model_unchanged(document, root) hashes root / entry["path"] for
each entry of document["inputs"]["modelUnderTest"]["files"] and compares to entry["sha256"]. The committed preregistration
lists scripts/astr_sky.py (3da19d3a...), scripts/astr_zone.py (3893d3fb...), test/fixtures/astr_sky_model.vectors.json
(59a3b391...) and docs/data/natural/natural-term-decisions.json (4525bc75...). The blob at 50784cd hashes to 3da19d3a... and
test/fixtures/astr_sky_model.uncalibrated.vectors.json hashes to 59a3b391... (both measured). So a temporary root holding
the snapshot at scripts/astr_sky.py and the uncalibrated vectors at test/fixtures/astr_sky_model.vectors.json satisfies the
unchanged guard. No frozen file needs editing.
</objective>

<execution_context>
@/Users/hp/Desktop/Work/Repositories/Astr/.claude/gsd-core/workflows/execute-plan.md
@/Users/hp/Desktop/Work/Repositories/Astr/.claude/gsd-core/templates/summary.md
</execution_context>

<context>
@.planning/STATE.md
@CLAUDE.md
@.planning/quick/261213-2ex-apply-the-two-confirmed-calibration-offs/261213-2ex-SUMMARY.md

Measured facts the tasks rely on (planning time, commit f501e1b):
- Baseline: scripts/.venv/bin/python -m unittest discover -s scripts -p 'test_*.py' runs 779 tests, all green, about 30 s.
  node website/scripts/sync-source.mjs --check prints "ok 118 source copies match". website/content/source/manifest.json lists
  scripts/astr_sky.py, lib/core/utils/astr_sky_model.dart and test/fixtures/astr_sky_model.vectors.json but neither of the two
  docs nor any test, so editing the docs needs no sync.
- git check-ignore returns 1 (not ignored) for scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt and scripts/frozen/README.md.
  docs/calibration_before_after.md is already tracked, so no force-add is needed anywhere.
- .gitattributes holds only linguist-generated lines and has NO trailing newline.
- All 12 files in FROZEN in scripts/test_calibration_before_after.py are byte-identical between 50784cd and the working tree.
- Frozen-study reproduction trial (throwaway clone outside the repo, overlay snapshot as scripts/astr_sky.py and the
  uncalibrated vectors as test/fixtures/astr_sky_model.vectors.json, data/ symlinked): with the original history present all
  six study checks exit 0. In a history-less copy (git archive, git init, one commit) verdict_prereg --check --models,
  offset_confirmation_prereg --check --inputs and offset_confirmation_score --check-report exit 0, while verdict_check --check,
  zone_ground/offset_confirmation_inputs --check and offset_confirmation_score --check exit 1 because the receipts record the
  original preregistration commit hash. Task 3 re-measures this and documents what it observes.
- History-less full suite today (git archive, git init, one commit): 5 failures. Three are the tests this plan rewrites
  (the calibrated-files test in test_verdict_prereg and the two FrozenFileTests). The other two are OUT OF SCOPE (not named
  in the owner brief): test_calibrate_zones PreregVersionTest test_frozen_version_one_pin_matches_repository_history, and
  test_calibration_before_after ResultFileTests test_the_committed_result_is_byte_identical_to_a_fresh_run, whose result file
  embeds the real preregistration commit hash.
</context>

<tasks>

<task type="auto" tdd="true">
  <name>Task 1: Commit the frozen snapshot, its README, the byte-safety attribute and test_frozen_snapshot.py (tests first)</name>
  <files>scripts/test_frozen_snapshot.py, scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt, scripts/frozen/README.md, .gitattributes</files>
  <read_first>
    scripts/verdict_prereg.py (verify_model_unchanged, file_sha256, PreregError; do NOT edit),
    scripts/test_verdict_prereg.py lines 1-40 and 165-221 (the only() helper and the three FrozenModelOnTheCalibratedTreeTests, for naming style),
    docs/data/verdict/calibration-decisions.json (keys uncalibratedModelCommit, uncalibratedModelFiles, uncalibratedVectorsCopy)
  </read_first>
  <behavior>
    - Test 1: the snapshot file exists and its sha256 equals the entry for scripts/astr_sky.py in docs/data/verdict/preregistration.json, starts with 3da19d3a, and equals the uncalibratedModelFiles entry in docs/data/verdict/calibration-decisions.json.
    - Test 2: scripts/frozen holds exactly README.md and the snapshot; no __init__.py; the snapshot name does not end in any importlib.machinery.all_suffixes() suffix; scripts/frozen is on no sys.path entry; the snapshot has no executable bit.
    - Test 3: README.md names the full commit 50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6, the full sha256, the words frozen and "never imported", and scripts/astr_sky.py as the live model.
    - Test 4 (hard fail, never skip): assemble_uncalibrated_root raises AssertionError when the snapshot path or the vectors path is not a file; the test asserts AssertionError (a skip would surface as skipped, which the test also rules out).
    - Test 5: a snapshot with one byte appended, assembled through the helper's snapshot= parameter, makes verify_model_unchanged raise PreregError whose message names scripts/astr_sky.py.
    - Test 6: the assembled root contains exactly the two guarded paths by default and exactly four with with_unchanged_live_files=True, each byte-equal to its source.
    - Test 7 (scan unit tests on a synthetic temp tree): a dart file, a non-test python file and a yaml file that reference scripts/frozen or the snapshot stem or a frozen import or a quoted frozen path join are reported; the same text in a file named test_x.py is not; a path listed in the allowed_paths argument is not; a dict key written as "frozen": 1 is not; node_modules, .git, .planning and a root-level data directory are pruned.
    - Test 8 (real tree): the scan over the repository root returns an empty list.
  </behavior>
  <action>
    Order matters. Write the tests first, see them fail hard, then add the snapshot.

    Step A. Write scripts/test_frozen_snapshot.py with the Write tool. Module docstring: what it proves, that it never skips, that it never runs git. Insert the scripts directory on sys.path, then import verdict_prereg as vp (same pattern as scripts/test_verdict_prereg.py). Standard library only. Module constants: ROOT; FROZEN_DIR (scripts/frozen); SNAPSHOT_NAME astr_sky_uncalibrated_50784cd.py.txt; SNAPSHOT; README; UNCALIBRATED_VECTORS (test/fixtures/astr_sky_model.uncalibrated.vectors.json); MODEL_PATH scripts/astr_sky.py and VECTORS_PATH test/fixtures/astr_sky_model.vectors.json (the two paths the guard reads, taken from the committed preregistration and asserted equal to its entries in a test); UNCHANGED_LIVE_FILES (scripts/astr_zone.py, docs/data/natural/natural-term-decisions.json); BASE_COMMIT 50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6; FROZEN_STUDY_REPRODUCTION_PATHS, an empty tuple whose comment says: the only non-test file allowed to reference scripts/frozen would be a reproduction script listed here by a reviewed edit; today the reproduction is a documented procedure (markdown) and the tests, so it is empty.

    Helper assemble_uncalibrated_root(directory, snapshot=SNAPSHOT, vectors=UNCALIBRATED_VECTORS, with_unchanged_live_files=False): for each of snapshot and vectors, raise AssertionError (never SkipTest) with a message that names the file, says the frozen model cannot be proved without it, and says to restore it from commit 50784cd or from history and that the test never skips. Then create parent directories under directory and copy bytes (shutil.copyfile) of the snapshot to scripts/astr_sky.py and of the vectors to test/fixtures/astr_sky_model.vectors.json; when with_unchanged_live_files is true also copy the two live files to their own relative paths. Return the root as a Path. The helper must not call git.

    Scan function frozen_references(root, allowed_paths=FROZEN_STUDY_REPRODUCTION_PATHS): os.walk the root; prune directory names .git, node_modules, .venv, venv, __pycache__, .dart_tool, .next, build, Pods, .gradle anywhere, and the root-level directories data, .planning, .claude (prune by relative path, NOT by name, because lib/data must still be scanned); skip scripts/frozen itself; only read files whose suffix is one of .py .dart .js .mjs .cjs .ts .tsx .jsx .sh .yaml .yml .toml .json and whose size is under 2,000,000 bytes (decode with errors="ignore"); treat a file as allowed when its basename matches test_*.py, *_test.dart, *.test.ts, *.test.tsx, *.spec.ts or *.spec.tsx, or its relative posix path is in allowed_paths. A file is reported when any of these multiline patterns matches: scripts followed by a slash or backslash then frozen as a word; the snapshot stem astr_sky_uncalibrated_50784cd; a line starting with from or import then frozen as a word; a quoted frozen string directly preceded by a slash, comma or open parenthesis (a path join such as a Path slash-join or os.path.join) and directly followed by a slash, comma, closing parenthesis, closing bracket or end of line. Return the sorted relative posix paths.

    Test classes: SnapshotFileTests (behavior 1, 2, 3), AssembledRootTests (4, 5, 6), ImportGuardTests (7, 8). Failure messages must be explicit, for example the real-tree test lists the offending files and says only tests and listed reproduction paths may reference scripts/frozen. End with the usual unittest.main guard. Do not write the git object-lookup, git-show or checkout-of-the-base-commit literals anywhere in this file, not even in comments or docstrings (Task 2 greps all three test files for them).

    Step B. Run scripts/.venv/bin/python scripts/test_frozen_snapshot.py. Expected RED: the snapshot and README tests FAIL by assertion (the folder does not exist yet) and the scan unit tests pass. Confirm the output reports failures, not skips and not import errors. That is the hard-fail proof for B-08.

    Step C. Create the snapshot with the shell, not an editor: make scripts/frozen, then redirect the output of the git blob read of scripts/astr_sky.py at commit 50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6 into scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt (the Write and Edit tools can change the trailing newline). This is the one authoring-time use of git history; no test does it. Immediately assert, before anything is staged: the file is 14340 bytes; its sha256 starts with 3da19d3a; and it equals the sha256 recorded for scripts/astr_sky.py in docs/data/verdict/preregistration.json (read the JSON, do not retype the hash); a byte comparison against a second read of the same blob is identical. Do not add a header, comment or newline: the hash must not change (B-03). The name cannot shadow astr_sky and, with the .txt suffix, cannot be imported (B-04); do not create __init__.py or any other file in the folder besides the README.

    Step D. Write scripts/frozen/README.md (plain, short, no emojis, no em dashes). Content: this folder is FROZEN and NOT LIVE; the single data file is a byte-identical copy of scripts/astr_sky.py as it was at commit 50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6 (the uncalibrated model, before the calibration offsets), sha256 3da19d3aa8519bf46cc91f2f21b04be6a8c66a332617f7a0d1dd5640d8c5c926, the value pinned by docs/data/verdict/preregistration.json; it is never imported by the app, the website or any live code, and scripts/astr_sky.py is the live model; it has no header because a header would change the hash; it has a .txt suffix on purpose so it can never be imported or shadow astr_sky; read-only means by contract (the hash is pinned by tests and git cannot store a read-only bit), so never edit, reformat, regenerate or rename it; who may read it (scripts/test_frozen_snapshot.py, scripts/test_verdict_prereg.py, scripts/test_calibration_before_after.py, and the documented reproduction of the frozen studies, which copies it into a throwaway root as scripts/astr_sky.py next to test/fixtures/astr_sky_model.uncalibrated.vectors.json, sha256 59a3b391081abbaffe726917a755d92d82295e4ae127bcfe85d976a5e7c577b1, copied to test/fixtures/astr_sky_model.vectors.json there); why it exists (history may not survive a squash merge); point to scripts/calibration_research_note.md for the recipe.

    Step E. Append to .gitattributes with the Edit tool (the file has no trailing newline: replace the last line, the gr.dart linguist-generated line, with itself followed by a newline, a one-line comment saying the frozen snapshot must never get line-ending conversion because its sha256 is pinned, and the line scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt -text). Confirm git check-attr text on that path reports unset.

    Step F. Re-run scripts/.venv/bin/python scripts/test_frozen_snapshot.py: all green. Run git check-ignore -v on the snapshot and the README: both exit 1 (not ignored); no force-add is needed.

    Step G. Stage ONLY the four named paths by explicit path (never git add -A or a directory, never .planning/state.json), confirm git diff --cached --name-only lists exactly those four, and commit with message "test(quick-261213-dkr): commit the frozen uncalibrated model snapshot, README and import guard" followed by a blank line and the line "Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>".

    Do not edit scripts/verdict_prereg.py, scripts/astr_sky.py or any frozen artifact. Do not use fixture bytes from anywhere but git history at 50784cd and the existing uncalibrated vectors file.
  </action>
  <verify>
    <automated>scripts/.venv/bin/python scripts/test_frozen_snapshot.py && test "$(shasum -a 256 scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt | cut -d' ' -f1)" = "$(git show 50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6:scripts/astr_sky.py | shasum -a 256 | cut -d' ' -f1)" && test "$(git show HEAD:scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt | shasum -a 256 | cut -c1-8)" = "3da19d3a" && test "$(git check-attr text -- scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt | sed 's/.*: //')" = "unset" && ! git check-ignore -q scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt scripts/frozen/README.md && test "$(git show --name-only --format= HEAD | LC_ALL=C sort | tr '\n' ' ')" = ".gitattributes scripts/frozen/README.md scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt scripts/test_frozen_snapshot.py "</automated>
  </verify>
  <done>scripts/frozen holds the 14340-byte header-less snapshot (sha256 3da19d3a..., equal to the preregistered value and to the blob at 50784cd) and a README stating it is frozen, not live and never imported; test_frozen_snapshot.py is green, was red before the snapshot existed, and proves hard failure on missing or altered files and the import guard; the four files are committed, the commit does not contain .planning/state.json.</done>
</task>

<task type="auto" tdd="true">
  <name>Task 2: Re-express the two git-dependent tests on the snapshot and the uncalibrated vectors</name>
  <files>scripts/test_verdict_prereg.py, scripts/test_calibration_before_after.py</files>
  <read_first>
    scripts/test_verdict_prereg.py lines 165-221 (FrozenModelOnTheCalibratedTreeTests),
    scripts/test_calibration_before_after.py lines 1-42 and 286-297 (imports, constants, FrozenFileTests),
    scripts/test_frozen_snapshot.py (the helper just committed),
    scripts/verdict_prereg.py lines 110-124 (verify_model_unchanged; do NOT edit)
  </read_first>
  <behavior>
    - test_verdict_prereg: the calibrated-files test builds the temporary root with assemble_uncalibrated_root(directory) and calls the unchanged vp.verify_model_unchanged on the committed document restricted to the two calibrated paths with the existing only() helper; a PreregError becomes self.fail with the guard's message; a missing file is a failure, never a skip. The live-tree test for astr_zone.py and natural-term-decisions.json and the decisions-file equality test stay exactly as they are.
    - test_calibration_before_after: the reachability test is removed; a new guard test assembles the root with with_unchanged_live_files=True and proves ALL FOUR preregistered model files through the unchanged guard; a new pinned-hash test asserts every path in FROZEN still hashes to its pinned sha256 and that the table's keys equal FROZEN.
    - Both rewritten tests pass in a history-less copy of the repository.
  </behavior>
  <action>
    Work test-first where it is meaningful: write the new test bodies, run them against the committed snapshot (they should pass at once because Task 1 delivered the data), then prove they are history-independent in the Task 3 gate. Never edit scripts/verdict_prereg.py, scripts/verdict_check.py or any other frozen file.

    scripts/test_verdict_prereg.py: after the existing sys.path insert and "import verdict_prereg as vp", add "from test_frozen_snapshot import assemble_uncalibrated_root". Rename test_the_calibrated_files_match_their_blobs_at_the_uncalibrated_commit to test_the_calibrated_files_match_the_committed_snapshot_and_uncalibrated_vectors (owner: B-05). Its body: build document = only(committed_document(), CALIBRATED_FILES); keep the existing assertEqual that the two paths are exactly the restricted list; open a TemporaryDirectory; assemble the root with the helper (this places the snapshot at scripts/astr_sky.py and test/fixtures/astr_sky_model.uncalibrated.vectors.json at test/fixtures/astr_sky_model.vectors.json, which are the two paths the guard reads); call vp.verify_model_unchanged(document, root); catch vp.PreregError and call self.fail with a message that names the snapshot and the vectors copy and says the test never skips. Delete the DECISIONS-based commit lookup, the reachability branch and every subprocess object lookup from this test. Update the class docstring so it says the two calibrated files are proved from the committed snapshot scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt and the committed test/fixtures/astr_sky_model.uncalibrated.vectors.json through the unchanged guard, with no history needed, and that the other two files are still proved on the live tree. Keep subprocess and json imports (the make_repo tests and the decisions-file test still use them) and DECISIONS (third test).

    scripts/test_calibration_before_after.py: add the same helper import after the sys.path inserts. In FrozenFileTests remove test_base_is_reachable and replace test_every_frozen_file_is_byte_identical_to_the_uncalibrated_commit as follows (owner: B-06). New test test_the_preregistered_model_files_are_reproduced_from_committed_files: open a TemporaryDirectory, assemble the root with with_unchanged_live_files=True, load the full committed preregistration with vp (json from vp.PREREG_RELATIVE under ROOT), call vp.verify_model_unchanged(document, root) on the whole document so all four preregistered model files are proved, and convert PreregError to self.fail. New module constant FROZEN_SHA256: a dict mapping each of the twelve paths in FROZEN to its sha256; new test test_every_frozen_file_still_hashes_to_its_pinned_value: assertEqual(set(FROZEN_SHA256), set(FROZEN)), then for each path assertEqual(vp.file_sha256(ROOT / path), FROZEN_SHA256[path], path). Reason for the table: the old loop proved the other eleven frozen artifacts by reading them at the base commit; without a pin that coverage would vanish, and the files themselves must not gain a hash field (frozen). Generate the table once, at authoring time, with a throwaway Python snippet that for each path computes the sha256 of the base-commit blob (git history is allowed for this one-off) and of the working file, aborts if any pair differs, and prints dict entries; paste the printed values, do not retype them. Do not commit the snippet. Remove the hashlib and subprocess imports if they are now unused (grep first). Update the module docstring lines that say the frozen files must hash to their values at the uncalibrated commit so they say they hash to their pinned values. BASE and DECISIONS stay (ResultFileTests uses BASE).

    Do not write the git object-lookup literal, the git-show literal or the word for a separate checkout of the base commit anywhere in the three test files, including comments and docstrings; refer to them as "git history" in prose.

    Run both files with scripts/.venv/bin/python. Stage only scripts/test_verdict_prereg.py and scripts/test_calibration_before_after.py by explicit path, confirm git diff --cached --name-only lists exactly those two (never .planning/state.json), and commit with message "test(quick-261213-dkr): prove the frozen model hashes from the snapshot, not from git history" followed by a blank line and the line "Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>".

    Early history-independence check (cheap, outside the repository): extract git archive of HEAD into a throwaway directory, git init there with a throwaway identity and commit.gpgsign=false and commit once, symlink the repository's ignored data/ directory into it, run scripts/test_frozen_snapshot.py, scripts/test_verdict_prereg.py and scripts/test_calibration_before_after.py there with the repository's venv python, then remove the symlink and the directory. Expected: every test passes except test_the_committed_result_is_byte_identical_to_a_fresh_run (out of scope, pre-existing: its result file embeds the real preregistration commit hash). Any other failure means a rewritten test still depends on history: fix it before Task 3.
  </action>
  <verify>
    <automated>scripts/.venv/bin/python scripts/test_verdict_prereg.py && scripts/.venv/bin/python scripts/test_calibration_before_after.py && scripts/.venv/bin/python scripts/test_frozen_snapshot.py && ! grep -En 'cat-file|git show|worktree' scripts/test_verdict_prereg.py scripts/test_calibration_before_after.py scripts/test_frozen_snapshot.py && test "$(git show --name-only --format= HEAD | LC_ALL=C sort | tr '\n' ' ')" = "scripts/test_calibration_before_after.py scripts/test_verdict_prereg.py "</automated>
  </verify>
  <done>Both rewritten tests call the unchanged verify_model_unchanged on a temporary root built from the committed snapshot and the committed uncalibrated vectors, with no git history read; the live-tree assertions for astr_zone.py and natural-term-decisions.json are kept; the twelve frozen files are covered by a pinned hash table; none of the three test files contains a git object-lookup, git-show or checkout-of-the-base-commit literal; committed without .planning/state.json.</done>
</task>

<task type="auto">
  <name>Task 3: Document reproduction from the snapshot and run every gate</name>
  <files>scripts/calibration_research_note.md, docs/calibration_before_after.md</files>
  <read_first>
    scripts/calibration_research_note.md (whole file, 74 lines; "The rule" item 2 and "What reproduces where"),
    docs/calibration_before_after.md lines 149-166 ("Reproducing"),
    scripts/frozen/README.md (written in Task 1; the docs must agree with it)
  </read_first>
  <action>
    Step A. Measure before writing (the docs must state only what was observed). In a throwaway directory OUTSIDE the repository, outside any path under the repository, run both variants and record the exit code of each of the six study checks: scripts/verdict_prereg.py --check --models, scripts/verdict_check.py --check, scripts/offset_confirmation_prereg.py --check --inputs, scripts/zone_ground/offset_confirmation_inputs.py --check, scripts/offset_confirmation_score.py --check, scripts/offset_confirmation_score.py --check-report, all with the repository's scripts/.venv/bin/python.
    Variant 1 (history kept): clone the repository into the throwaway directory with git clone --shared, copy scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt over scripts/astr_sky.py in the clone, copy test/fixtures/astr_sky_model.uncalibrated.vectors.json over test/fixtures/astr_sky_model.vectors.json in the clone, symlink the repository's ignored data/ directory into the clone, run the six commands inside the clone, then remove the symlink with rm -f before removing the directory. Planning-time trial: all six exit 0.
    Variant 2 (history gone, as after a squash merge): extract git archive HEAD into a fresh throwaway directory, git init, set a throwaway user.name, user.email and commit.gpgsign=false in that directory only, git add -A and commit once, then the same overlay, symlink and six commands. Planning-time trial: the first, third and sixth exit 0; the second, fourth and fifth exit 1 (the receipts record the original preregistration commit hash and date, which a one-commit history cannot reproduce).
    If either variant prints something different, document what was observed, not the planning-time trial. Delete both throwaway directories afterwards. Nothing here touches the repository or the network.

    Step B. Edit scripts/calibration_research_note.md with the Edit tool (plain prose, no emojis, no em dashes, match the existing tone): (1) in "The rule" change "exactly one of" to cover three ways: the switch, working at commit 50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6 (keep the existing sentence about a temporary checkout of that commit), or the frozen snapshot scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt copied into a throwaway root as scripts/astr_sky.py together with test/fixtures/astr_sky_model.uncalibrated.vectors.json copied there as test/fixtures/astr_sky_model.vectors.json (sha256 3da19d3a... and 59a3b391..., both preregistered). (2) In "What reproduces where", keep the table and the existing commit-based recipe untouched (it still works), and add a second recipe block for the snapshot: a throwaway root made from a clone of the repository (git clone --shared, so the original history stays available), the two overlay copies, the data/ symlink, one example run of scripts/verdict_check.py --check from inside the root, and cleanup that removes the symlink before the directory. (3) Add the squash-merge note with the observed numbers from Step A: the snapshot keeps the model and vector bytes alive even if commit 50784cd is unreachable, and the model-hash guards (list the ones that passed) pass from it; the three checks that compare the receipts' recorded preregistration commit to the repository history (list the ones that failed) need the original commits and refuse without them, by design, because their frozen scripts and receipts are never edited. (4) Mention that scripts/test_verdict_prereg.py and scripts/test_calibration_before_after.py now prove the frozen model hashes from the snapshot and no longer need history, and point to scripts/frozen/README.md.

    Step C. Edit docs/calibration_before_after.md "Reproducing" (lines 155-163) the same way, shorter: keep the commit-based sentence, add the snapshot route (copy the snapshot into a throwaway root as scripts/astr_sky.py, with the uncalibrated vectors copy) and one sentence that history may not survive a squash merge, naming which checks then still pass from the snapshot and which need the original commits, and refer to scripts/calibration_research_note.md for the recipe. Keep the bold closing sentence about the uncalibrated model at commit 50784cd.

    Step D. Gates, in this order, after committing the two docs by explicit path (stage only scripts/calibration_research_note.md and docs/calibration_before_after.md; never .planning/state.json; commit message "docs(quick-261213-dkr): reproduce the frozen studies from the snapshot as well as from 50784cd" with a blank line and the line "Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>"):
    1. scripts/.venv/bin/python -m unittest discover -s scripts -p 'test_*.py' must be green (baseline 779 tests; expect more now). Report any red test with its name.
    2. node website/scripts/sync-source.mjs --check must print ok.
    3. Frozen and behaviour paths unchanged since the start commit: git diff --stat f501e1b HEAD over docs/data, scripts/verdict_check.py, scripts/verdict_prereg.py, scripts/verdict_bias_diagnostic.py, scripts/astr_zone.py, scripts/astr_sky.py, scripts/offset_confirmation_prereg.py, scripts/offset_confirmation_score.py, scripts/zone_ground, test/fixtures, lib and website prints nothing.
    4. History-less proof: from the committed HEAD, extract git archive into a throwaway directory, git init and commit once there, symlink the repository's data/ directory, run the full discover with the repository's venv python, strip colour codes and list FAIL and ERROR lines, then delete the directory. Expected: exactly two failures remain, both out of scope and pre-existing: test_calibrate_zones PreregVersionTest test_frozen_version_one_pin_matches_repository_history and test_calibration_before_after ResultFileTests test_the_committed_result_is_byte_identical_to_a_fresh_run. None may come from test_frozen_snapshot, FrozenModelOnTheCalibratedTreeTests or FrozenFileTests. Report these two to the orchestrator as remaining history dependencies; do not fix them (not in the owner brief; the second embeds the real preregistration commit hash).
    5. git status shows .planning/state.json still unstaged and no untracked file other than expected planning artifacts.
  </action>
  <verify>
    <automated>grep -q 'scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt' scripts/calibration_research_note.md && grep -q 'scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt' docs/calibration_before_after.md && grep -qi 'squash' scripts/calibration_research_note.md && grep -qi 'squash' docs/calibration_before_after.md && grep -q '50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6' scripts/calibration_research_note.md && scripts/.venv/bin/python -m unittest discover -s scripts -p 'test_*.py' && node website/scripts/sync-source.mjs --check && test -z "$(git diff --stat f501e1b HEAD -- docs/data scripts/verdict_check.py scripts/verdict_prereg.py scripts/verdict_bias_diagnostic.py scripts/astr_zone.py scripts/astr_sky.py scripts/offset_confirmation_prereg.py scripts/offset_confirmation_score.py scripts/zone_ground test/fixtures lib website)" && test "$(git show --name-only --format= HEAD | LC_ALL=C sort | tr '\n' ' ')" = "docs/calibration_before_after.md scripts/calibration_research_note.md "</automated>
  </verify>
  <done>Both docs describe reproducing the frozen studies from the snapshot (throwaway root, scripts/astr_sky.py) and from commit 50784cd, state that history may not survive a squash merge, and name exactly which study checks still pass from the snapshot without history and which need the original commits, as measured; every scripts/test_*.py and the website sync check are green; the frozen artifacts, model, vectors, app and website are unchanged since f501e1b; a history-less copy fails only the two named out-of-scope tests; .planning/state.json was never staged.</done>
</task>

</tasks>

<threat_model>
## Trust Boundaries

| Boundary | Description |
|----------|-------------|
| repository file to test | the snapshot, vectors copy and docs are committed text that tests trust only after hashing |
| snapshot to live code | a file under scripts/ that could be imported and shadow the live astr_sky module |
| throwaway root to repository | reproduction recipes copy the snapshot and symlink the ignored data/ directory |

## STRIDE Threat Register

Threat IDs continue the phase numbering rule; this quick task has no earlier T-dkr IDs. T-dkr-SC is reserved and kept.

| Threat ID | Category | Component | Severity | Disposition | Mitigation Plan |
|-----------|----------|-----------|----------|-------------|-----------------|
| T-dkr-01 | Tampering | scripts/frozen/astr_sky_uncalibrated_50784cd.py.txt | high | mitigate | sha256 asserted equal to the preregistered value before the commit and on every test run through the unchanged verify_model_unchanged; a missing or altered snapshot is a hard failure, proved on throwaway copies; .gitattributes marks it -text so no line-ending conversion changes the bytes |
| T-dkr-02 | Tampering | snapshot shadowing or being imported by live code | high | mitigate | non-.py name, no __init__.py, scripts/frozen on no sys.path, folder holds only README and snapshot, and a repository scan test fails if anything other than a test or a listed reproduction path references scripts/frozen |
| T-dkr-03 | Tampering | frozen artifacts edited while rewriting tests | high | mitigate | no frozen file is in files_modified; a pinned sha256 table for the twelve frozen files replaces the old base-commit comparison; Task 3 diffs the frozen and behaviour paths against f501e1b and requires empty output |
| T-dkr-04 | Repudiation | reproduction docs claiming results that were not observed | medium | mitigate | Task 3 measures both reproduction variants first and documents only the observed exit codes |
| T-dkr-05 | Information disclosure | .planning/state.json or local data staged by accident | low | mitigate | explicit-path staging only, post-commit check that HEAD does not list state.json; the data/ directory is symlinked into throwaway roots, never copied or committed |
| T-dkr-06 | Denial of service | scan test walking data/ (3.3 GB) or node_modules | low | mitigate | prune by relative path for root-level data, .planning, .claude and by name for node_modules, .venv, venv, .git, build and similar; size cap 2,000,000 bytes per file |
| T-dkr-SC | Tampering | npm/pip/cargo installs | high | accept | no package is installed or added by this plan; no install task, so no package-legitimacy checkpoint is needed |
</threat_model>

<verification>
Plan-level checks, after all three tasks:

1. scripts/.venv/bin/python -m unittest discover -s scripts -p 'test_*.py' green (more than the 779-test baseline) and node website/scripts/sync-source.mjs --check ok.
2. The snapshot equals the blob at 50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6 byte for byte and its sha256 equals the preregistered 3da19d3aa8519bf46cc91f2f21b04be6a8c66a332617f7a0d1dd5640d8c5c926.
3. History-less copy of HEAD (git archive, git init, one commit, data/ symlinked): only test_calibrate_zones PreregVersionTest test_frozen_version_one_pin_matches_repository_history and test_calibration_before_after ResultFileTests test_the_committed_result_is_byte_identical_to_a_fresh_run fail, both pre-existing and out of scope.
4. git diff --stat f501e1b HEAD over the frozen, model, vector, lib and website paths is empty; the only changed files are the eight listed in files_modified.
5. HEAD of each task commit does not list .planning/state.json; it is still an unstaged modification.
</verification>

<success_criteria>
- The two tests that read git objects now prove the frozen model hashes from committed files through the unchanged guard on a temporary root.
- A missing or altered snapshot fails hard; nothing skips.
- Nothing but tests (and a currently empty list of reproduction paths) references scripts/frozen, and the snapshot cannot be imported.
- The reproduction docs describe both the commit route and the snapshot route and are honest about what a squash merge removes.
- No frozen artifact, model, vector, app or website behaviour changed; no network used.
</success_criteria>

<output>
After completion, create `.planning/quick/261213-dkr-make-the-frozen-model-hash-tests-indepen/261213-dkr-SUMMARY.md` (do not stage .planning/state.json). Report: the snapshot hash and size, the six reproduction exit codes in both variants, the full-suite test count and any red test, the history-less failures, and these decisions made while planning: the .py.txt snapshot name, the pinned hash table for the other eleven frozen files, the .gitattributes line, the empty FROZEN_STUDY_REPRODUCTION_PATHS tuple, and the two out-of-scope history dependencies.
</output>
