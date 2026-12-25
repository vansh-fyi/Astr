---
phase: quick-261225-cud
plan: 01
type: execute
wave: 1
depends_on: []
files_modified:
  - docs/iss-orbit-qualification.md
  - scripts/ephemeris/qualify_iss_orbit.py
autonomous: true
requirements: [QUICK-261225-cud, ISS-04]
estimate:
  tokens: 24000
  raw_tokens: 24000
  tasks: 3
  confidence: low
must_haves:
  truths:
    - The amended ISS-only criterion (worst sample at most 2.0 degrees at perigee altitude, counting only data captured on or after 2026-12-28T03:41:00Z) is committed in docs/iss-orbit-qualification.md, with the seen-first disclosure, before any run of the new method on the cache.
    - compare --report scores older element sets against a later fresh element set near its epoch, both signed sides, and reports pairs whose truth set was fetched before the cutoff as diagnostics that never count and never veto.
    - A truth set older than the freshness cap, or fetched on the same date as the older set, is refused; the self-test proves both and proves a short passing window beats a longer failing one.
    - The NASA OEM is a secondary check that runs only when a release created on or after the cutoff exists, can only block, and never qualifies.
    - No production age limit is enabled; lib/ is untouched, SatelliteObserving.qualifiedElementAge is still empty, and every report says productionLimitEnabled is false even for a qualified verdict.
    - No network request is made and no value derived from a capture is committed.
  artifacts:
    - path: docs/iss-orbit-qualification.md
      provides: Section 8, the preregistered amended criterion, method, seen-first disclosure and change control; updated status, captures, due dates and gates.
      contains: "Amended ISS-only criterion"
    - path: scripts/ephemeris/qualify_iss_orbit.py
      provides: The later-fresh-set method, the amended window rule, the secondary NASA check and their self-test.
      contains: "AMENDED_LIMIT_DEGREES"
  key_links:
    - from: scripts/ephemeris/qualify_iss_orbit.py
      to: docs/iss-orbit-qualification.md
      via: the self-test reads section 8 and fails if a constant in the script is not the number written there
    - from: scripts/ephemeris/qualify_iss_orbit.py compare
      to: scripts/ephemeris/validate_iss_orbit.dart
      via: replay_sgp4 for both element sets of every pair
---

<objective>
Resolve the open D-02 gate for the ISS on the owner's delegation of 2026-12-25 ("address whatever gaps, think what is best, let's get it rolling"), without enabling anything. Replace the 0.25 degree bar by a use-based ISS-only bar of 2.0 degrees (about 14 km or 1.8 s of travel at the ISS perigee), and add a second reference method that needs no NASA accuracy statement: an older element set propagated forward against a later fresh element set near that set's epoch, with the fresh set's own accuracy stated and bounded.

Purpose: D-02 stopped the phase because the NASA OEM states no accuracy and the 0.25 degree bar is under 2 km at the ISS perigee. Evidence of 2026-12-25 shows the real limit is how fresh the set is, and that SatFleet Live and issinfo.net both just refresh elements often. The rule must be changed in writing before the next score is read (17-07 resume step 3, D-01 predeclare before comparing) and only data not used to set it may qualify.

Output: section 8 of docs/iss-orbit-qualification.md (committed alone, first); the pair method, amended window rule, secondary OEM check and self-test in scripts/ephemeris/qualify_iss_orbit.py; one real `compare --report` on the held cache recorded as counts and pass or fail only.

Why no tracer-first task: the owner's constraint fixes the order. The rule must be committed before any score exists (D-01), so Task 1 is the preregistration alone. Task 2 carries the whole path end to end on synthetic arcs (first self-test group), and Task 3 runs the real cache.

Multi-source coverage audit.
- GOAL (resolve D-02 for the ISS, amended use-based bar, second reference method, no enablement): Task 1 (rule), Task 2 (method), Task 3 (real run). Covered.
- REQ ISS-04 (advanced, not completed: the age limit stays unqualified) and QUICK-261225-cud: all tasks.
- RESEARCH (evidence of 2026-12-25: a 16 h old set matches a live reading within 0.3 to 0.8 km, a 5.4 d old set within about 15 km; the NASA OEM is byte-identical to the 20 Dec capture, created 2026-12-18, so it cannot separate SGP4 error from reference error; both trackers refresh elements often and forecast 1 to 7 days): the first two drive U, the cap and the pair method (Task 1 sections 8.2, 8.4; Task 2); the second drives the OEM secondary role (8.7); the third drives the cadence note in 8.6. Covered.
- CONTEXT: D-01 (predeclare before comparing; Phase 16 rules stand except where the owner amends them in writing) and D-02 (owner decision, here delegated and recorded; no assumed limit ships) are implemented by Tasks 1 to 3; D-08 (list ends at the trusted age, at most 10 days) is untouched because candidate windows stay 1, 2, 3, 5, 7, 10, 14. Covered. Nothing from Deferred Ideas is planned.

Disclosure choice: the earlier diagnostic values (the 0.25 degree result, the longer-window diagnostic angles, the live-reading differences) are named as seen first but their numbers are not written into committed files, because docs/iss-orbit-qualification.md section 4 and docs/satellite-qualification.md section 2 forbid committing anything computed from a capture, and 17-07 recorded that as a decision. If the owner wants rounded figures in the disclosure, that is a separate owner decision; it is not made here.
</objective>

<execution_context>
@.claude/gsd-core/workflows/execute-plan.md
@.claude/gsd-core/templates/summary.md
</execution_context>

<context>
@.planning/STATE.md
@CLAUDE.md
@.planning/phases/17-iss-tracking-in-objects/17-07-SUMMARY.md
@.planning/phases/17-iss-tracking-in-objects/17-01-SUMMARY.md
@docs/iss-orbit-qualification.md
@docs/satellite-qualification.md
@scripts/ephemeris/qualify_iss_orbit.py
@scripts/ephemeris/validate_iss_orbit.dart

Facts the executor needs (checked while planning, nothing was scored):
- Held element sets in data/reference-cache/celestrak-gp: first fetched 2026-12-20T16:42:26Z (its manifest entry says rejected because of an old designator check; held_evidence re-judges the bytes with the current checks and accepts them), second fetched 2026-12-25T03:41:02Z (sha256 84e4cea88e5aeb46895fca41c88f3bf0512b4752e8c41e0a15253f607b776a0e, 373 bytes). Both read as counted element sets (72 h apart rule). Both were fetched less than 24 h after their own epoch.
- Held NASA releases in data/reference-cache/nasa-iss-oem: fetched 2026-12-20T16:42:50Z and 2026-12-25T03:41:03Z, byte-identical (sha256 ffc7214b2db8a0b8560c06094478f857a6eed5d98293e9993070e0b84c17c183, 717431 bytes, CREATION_DATE 2026-12-18T16:54:39Z). Neither is a "fresh release" under the new rule.
- Earliest third capture: 2026-12-28T03:41:02Z (72 h after the second fetch). This is the first data the amended rule can count.
- The production switch is `SatelliteObserving.qualifiedElementAge` in lib/features/catalog/data/services/satellite_observing.dart, an empty const map. Do not edit that file or anything under lib/.
- Self-test baseline before this plan: 76 checks with system python3, 77 with the pinned wheels. The original checks stay and keep passing.
- Frame-dependent checks need the pinned wheels. The scratch venv is at /private/tmp/claude-501/s/052942791630/scratchpad/venv (call it ISS_VENV). If it is gone, rebuild it offline: check the three wheel digests in data/reference-cache/python-wheels against the table in scripts/ephemeris/README.md, run `python3 -m venv "$ISS_VENV"`, then `"$ISS_VENV/bin/python" -m pip install --no-index --no-deps data/reference-cache/python-wheels/*.whl`. Never use the network and never add a package.
- Commits: stage only the named paths (never `git add -A`, never anything under .planning, never CLAUDE.md); commit on the current branch (main, as every Phase 17 commit); do not push; end every commit message with the line `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. The doc is tracked; if git reports the path ignored, use `git add -f` on that one path.
- Base commit for diff guards: ddbcd4b.
</context>

<tasks>

<task type="auto">
  <name>Task 1: Preregister the amended ISS-only criterion (documentation only, commit alone, before any score)</name>
  <files>docs/iss-orbit-qualification.md</files>
  <read_first>docs/iss-orbit-qualification.md, docs/satellite-qualification.md (section 3), .planning/phases/17-iss-tracking-in-objects/17-07-SUMMARY.md (How to Resume), data/reference-cache/manifest.json (digests only)</read_first>
  <action>
Edit docs/iss-orbit-qualification.md with scoped Edit calls only. Do not run compare, capture, inventory, the Dart replay or any network command in this task: this task is the preregistration (D-01) and its commit must exist before any score of the new method does. Leave every line from the heading "## 1. Scope" through the heading "## 4. Commands" byte-identical: the amendment is additive, and a failed rule is reported, never loosened (existing sentence in the status paragraph). Write no element value, element epoch, state or difference value taken from a capture, and no number from the earlier diagnostics.

(a) Status paragraph at the top: new date 2026-12-25; two element sets and one NASA release (fetched twice, byte-identical) are held; nothing is qualified; the app computes no ISS position or pass; no production age limit is enabled; section 8 holds an amended criterion preregistered on 2026-12-25 under the owner's delegation of D-02; sections 1 to 3 are unchanged.

(b) Section 5: add the two 2026-12-25 captures to the table (CelesTrak 03:41:02Z and NASA 03:41:03Z; HTTP 200; bytes and sha256 as in the manifest and the facts above, checked against data/reference-cache/manifest.json before writing; state that the NASA file is byte-identical to the 2026-12-20 capture and still created 2026-12-18T16:54:39Z). Replace the "Due, run by hand" table: the third element set, earliest 2026-12-28T03:41:02Z, is the first the amended rule can count; further element sets at least 3 days apart; a NASA re-fetch only when NASA has published a newer file (an unchanged file adds nothing). Keep the sentences about lost releases and about longer windows needing more dates.

(c) New section "## 8. Amended ISS-only criterion (preregistered 2026-12-25)" with these numbered parts, in plain prose and tables, no code blocks:
8.1 Why. D-02 stopped on two facts: no bound on the NASA reference, and the 0.25 degree bar (set for orbits much higher than the ISS and as half of the product bar) is under 2 km at an ISS perigee near 410 km. The owner delegated the decision on 2026-12-25; 17-07 allowed a rule change written before the next score is read. This section is that writing.
8.2 Seen first. Name, without values, what was seen before this section: the 17-07 first comparison (the held first element set against 0.25 degrees in the 1-day window, and the diagnostic angles of the longer windows); the comparison of the held element sets with the live readings of two public ISS trackers on 2026-12-25 (a set about 16 hours old and one about 5 days old); the finding that the second NASA capture equals the first; and the freshness lags of the two held element sets, known when the cap of 8.4 was chosen. State that the constants below were therefore set after seeing them, so the first and second element sets cannot qualify anything, and only data not used to set the rule may: a truth set fetched on or after 2026-12-28T03:41:00Z (the third capture and later ones). Values are not repeated (section 4), and `compare --report` reproduces the diagnostics locally.
8.3 Criterion. ISS only (NORAD 25544); no other object or class changes. `atan((d + U) / h)` at most 2.0 degrees at every sample of every counting pair, where d is the distance between the two propagated positions at the same UTC instant, U is 2.0 km (8.4) and h is the WGS72 perigee altitude of the element set being propagated (radius 6378.135 km, as in section 3). Derivation from use: the page tells an observer when and where to look for a bright point that crosses the sky in minutes; 2.0 degrees is about 14 km at the ISS perigee, about 1.8 s of travel at about 7.7 km/s, and about a thumb's width at arm's length. It is looser than the 0.5 degree product bar in docs/satellite-qualification.md sections 3 and 5, so the validity wording must carry the stated error when a limit is enabled (plan 17-07 Task 3). The 0.25 degree rule stays in the report as a diagnostic that decides nothing.
8.4 Method: a later fresh element set as the reference. Definitions: the older set is propagated forward; the truth set is a later element set that is fresh, meaning fetched at most 24 hours after its own epoch. Truth instants: its epoch plus or minus 6 hours, every 5 minutes. Both sets are propagated with the app's SGP4 (the Dart replay) to TEME at the same instant, so the distance needs no frame transform; the SGP4 versus CSPICE control of section 7 still runs. Both signed sides come from the same pair: the forward sample (older set, positive age, truth set fresh near its epoch) and the backward sample (the later set propagated back to the older set's epoch, negative age, with the older set as truth, so the older set must be fresh too). U = 2.0 km is a stated bound, not a NASA statement and not read from any file: the 16 h old set agreed with a live display to under 1 km and truth is used only within 6 hours of its epoch, but the live display may share the CelesTrak feed, so that is agreement and not independence; 2.0 km is a judgement with margin, it uses about a seventh of the budget, and the report says so. It cannot be changed from the command line; the `--reference-uncertainty-km` flag applies only to the legacy NASA diagnostic.
8.5 Refusals, each reported with its reason and counting nothing: truth set not later than the older set; fetched on the same UTC date as the older set; fetched less than 72 hours after it; older than the 24 hour cap at its fetch; older set older than the cap (no backward truth); either propagation returns no state; a manoeuvre listed in a held release between the two epochs widened by 6 hours (reported, not counted).
8.6 Counting and windows. A pair counts only if its truth set was fetched on or after 2026-12-28T03:41:00Z; every other valid pair is a diagnostic: its angle is printed, it never counts and never vetoes. Candidate windows stay 1, 2, 3, 5, 7, 10 and 14 days. A window fails, and so do all longer ones, if any sample of a counting pair with absolute age inside it exceeds the limit. A window is supported when the counting pairs that pass on every sample and reach that age on both signs (their largest absolute sample age is at least the window) involve at least three distinct element sets, which are three distinct dates at least 3 days apart. The window chosen is the largest supported window that has not failed. Stated assumption: error does not shrink with age between measured ages, so a window shorter than a pair's age rests on the far end. With captures 72 hours apart the shortest pair is about 3 days old, a transient between pair ages is not seen, and manoeuvres are not covered.
8.7 NASA OEM, secondary only. A fresh release is one created on or after 2026-12-28T03:41:00Z. Without one the check reads "not run". With one, the legacy comparison runs on fresh releases alone and its diagnostic angle (no U, since NASA states none) must not exceed 2.0 degrees inside the chosen window (the 1-day window if none is chosen); a failure blocks. It never qualifies and never supplies U.
8.8 Verdicts. Qualified: a window is chosen, every control passed and the secondary check did not fail. Blocked: an input, right, control or the secondary check failed, or counting pairs involve at least three distinct element sets and no window is chosen (a statement about the evidence on hand; the next capture is scored the same way, and D-02 stays with the owner). Pending: otherwise.
8.9 Unchanged. Three element sets on distinct dates at least 72 hours apart; both signed sides; the candidate windows; the manoeuvre rule; owner ISS-only scope; the frame, SGP4 versus CSPICE and interpolation controls; every limit of section 6.
8.10 Not done. No product age limit exists: SatelliteObserving.qualifiedElementAge stays empty and the ISS route keeps showing --:-- with the orbit-accuracy pill. Enabling is plan 17-07 Task 3, only after `compare --require-qualified` records a pass and the owner authorises the ISS-only entry.
8.11 Change control. A change to 2.0 degrees, U, the 24 hour cap, the 6 hour and 5 minute instants, the cutoff, the windows or the support rule is written here before the next score is read, or not made.

(d) Section 4: update the `compare` rows of the commands table so they say the verdict now comes from section 8, list the report fields amendedRule, diagnosticPairs, oemSecondary, legacyOemRule and productionLimitEnabled, and say the uncertainty flags apply to the legacy NASA diagnostic only. Section 6: update the rows (element sets on three dates: 2 held; counting evidence: none before the capture of 2026-12-28T03:41:02Z or later; bound on U: stated by the amended rule as a judgement, owner-reviewable; the held-set-fails row: superseded for counting by section 8 and kept as a diagnostic; ISS-only entry under the class rule: not decided, nothing enabled; new row: product wording of the 2.0 degree error before any enablement). Section 7: append one sentence pointing step (3) to section 8; do not edit the earlier text.

Commit only this file: message `docs(iss-orbit): preregister the amended ISS-only criterion before any score` with the Co-Authored-By line.
  </action>
  <verify>
    <automated>bash -c '
set -e
f=docs/iss-orbit-qualification.md
before=$(git show ddbcd4b:$f)
diff <(printf "%s\n" "$before" | sed -n "/^## 1\. Scope/,/^## 4\. Commands/p") <(sed -n "/^## 1\. Scope/,/^## 4\. Commands/p" $f)
grep -q "^## 8\. Amended ISS-only criterion" $f
for t in "2026-12-28T03:41:00Z" "2.0 degrees" "2.0 km" "24 hours" "6 hours" "5 minutes" "never counts"; do grep -q "$t" $f; done
changes=$(git diff ddbcd4b -- $f)
if printf "%s\n" "$changes" | grep -E "^\+[^+]" | grep -Eq "[0-9]+\.[0-9]{7,}"; then echo "long decimal added"; exit 1; fi
git diff --quiet ddbcd4b -- lib scripts
msg=$(git log -1 --format=%B)
printf "%s\n" "$msg" | grep -q "Co-Authored-By: Claude Sonnet 5.5"
'</automated>
  </verify>
  <done>Section 8 is committed alone with the seen-first disclosure, the 2.0 degree criterion, the later-fresh-set method with its stated U, the cutoff, the refusals, the window and support rule, the secondary OEM role, verdict mapping and change control; sections 1 to 3 are byte-identical to ddbcd4b; status, captures, due dates, commands and gates are current; no live value is committed; lib/ and scripts/ are untouched.</done>
</task>

<task type="auto" tdd="true">
  <name>Task 2: Implement the later-fresh-set method, the amended window rule and the secondary OEM check, with self-test</name>
  <files>scripts/ephemeris/qualify_iss_orbit.py</files>
  <read_first>scripts/ephemeris/qualify_iss_orbit.py (all of it, once), scripts/ephemeris/validate_iss_orbit.dart (header and request shape), docs/iss-orbit-qualification.md (section 8 as committed in Task 1)</read_first>
  <behavior>
    - Constants are pinned: the amended limit 2.0 degrees, U 2.0 km, cap 24 hours, truth half-window 6 hours, step 5 minutes, cutoff 2026-12-28T03:41:00Z; the legacy limit 0.25 degrees, the windows, the 3-set minimum and the 72 hour spacing are unchanged; each new constant also appears as the same number in section 8 of the doc.
    - check_pair refuses, with a distinct reason each: truth not later than the older set, truth from the same UTC date of fetch, fetched less than 72 hours apart, truth older than the cap at its fetch, older set older than the cap; a truth set exactly at the cap is accepted.
    - A pair whose truth set was fetched before the cutoff is reported as a diagnostic with its angle, is never counted, and never vetoes a window, even when it would fail the limit.
    - Short pass, long fail: with passing pairs about 3.5 days apart and failing pairs about 7 days apart the chosen window is 3, not a longer one.
    - Both signed sides: a pair that passes forward but fails backward supports nothing; a pair that reaches only one sign supports nothing.
    - Three distinct element sets are needed: one passing pair (two sets) leaves the verdict pending or blocked, never qualified; an unstated U blocks.
    - A listed manoeuvre between the epochs stops a pair counting.
    - Secondary NASA check: not run without a release created on or after the cutoff; with one it passes or fails against 2.0 degrees and a failure blocks; it can never produce a qualified verdict on its own.
    - Nothing enables a production limit: a qualified synthetic assessment still reports productionLimitEnabled false, and the bytes of satellite_observing.dart are identical before and after the self-test.
  </behavior>
  <action>
Edit only scripts/ephemeris/qualify_iss_orbit.py, in the existing style (standard library, Refused/refuse, plain functions). Per D-01 the rule is already committed; implement exactly section 8 and change no number. If section 8 is ambiguous or inconsistent with this code, fix the doc wording in the same commit (no number changes) and say so in the SUMMARY; this is still before any real score. Do not run compare, capture or any network command in this task. Never touch lib/, the Dart validator or the ledger checker.

Constants, next to the other predeclared ones: AMENDED_LIMIT_DEGREES 2.0; FRESH_SET_UNCERTAINTY_KM 2.0 with a one-line source string constant stating it is a stated judgement (section 8.4); FRESH_MAX_AGE_AT_FETCH 24 hours; TRUTH_HALF_WINDOW 6 hours; TRUTH_STEP 5 minutes; COUNTING_FROM 2026-12-28T03:41:00Z (UTC). Leave LIMIT_DEGREES, WINDOWS_DAYS, MIN_ELEMENT_SETS, ELEMENT_SPACING, select_window, assess, windows_of, age_samples, reach, covered and replay_arc behaviour as they are, so every original check passes unmodified.

New functions, all pure and taking an injected propagator so the self-test needs no Dart: check_pair(older, truth) raising Refused with the reasons in the behavior list (check same date before the 72 hour spacing, so the same-date reason is reachable; use wording containing "same date", "older than the freshness cap" and "72 hours"); truth_instants(centre); pair_samples(older, truth, propagate) returning (perigee km of the propagated set, signed age in seconds, distance km) for both signs, where propagate(gp, instants) returns TEME positions and raises Refused when any state is missing; build_pairs(sets, manoeuvres, propagate) over counted sets only, returning counting pairs, diagnostic pairs and refused entries with reasons, where a pair counts only if the truth set's fetch time is at or after COUNTING_FROM and no manoeuvre lies between the epochs widened by the half-window; select_window_amended(pairs, uncertainty_km) implementing section 8.6 (unstated U blocks); amended_assessment(sets, manoeuvres, propagate) returning the amendedRule block (limit, U and its source, cutoff, counts of counting, diagnostic and refused pairs, per pair fetch stamps, age in days and worst angle for diagnostics, per-window support and failure, chosen window, reason) plus productionLimitEnabled set to false for every verdict; fresh_releases(releases) keeping releases created on or after COUNTING_FROM; secondary_check(evidence, window_days) returning not run, pass or fail with the diagnostic angle without U against the amended limit inside the chosen window (1 day when none).

compare: keep its signature and exit semantics. After the existing blockers and control checks, build the real propagator from replay_sgp4 (offsets are instants minus each set's own epoch; a refused state becomes a Refused) and wrap it so a sample of its TEME states is compared with the CSPICE evsgp4 control within the existing 0.01 km and 1e-5 km/s limits, a failure blocking. Run amended_assessment on the held sets; run the legacy comparison on all releases unchanged and print it under legacyOemRule as a diagnostic that decides nothing; run the secondary check through replay_arc on fresh releases only, or report not run. Compose the verdict per section 8.8 (missing wheels, a blocker or a failed control is blocked, as the existing empty-cache check expects). Print uncertaintyKm and uncertaintySource as the amended U and its source, and add amendedRule, diagnosticPairs, oemSecondary, legacyOemRule and productionLimitEnabled. Keep every existing report key (verdict, windowDays, reasons, nextDue, d02, elementSetsHeld, releasesHeld, checks, manoeuvres); the top-level windowDays and windows now come from the amended rule and the legacy ones live inside legacyOemRule. Pin these names: amendedRule holds countingPairs (a number), diagnosticPairCount, refusedPairs (a list of reasons), setsInCountingPairs, windows, verdict, windowDays and reason; diagnosticPairs is a top-level list of entries with the two fetch stamps, the age in days and the worst angle; oemSecondary holds status, one of "not run", "pass" or "fail". The two uncertainty flags feed only the legacy block. Print no element value or state; printing a diagnostic or counting angle in degrees is allowed. In nextDue, list the next earliest element capture (last counted fetch plus 72 hours, never before COUNTING_FROM) whenever no window is chosen, not only while fewer than three sets are held. Update the module docstring and the inventory openGates strings to match.

Self-test (new group called from self_test, counts included in its total): a synthetic drift model where each synthetic element set's position at time t is the existing synthetic circle moved along track by DRIFT_KM_PER_DAY (3.0) times its age at t (name it so it cannot collide with the existing RATE constant; derive the along-track shift from the circle radius); synthetic sets built from SYNTHETIC_GP with the epoch text replaced, fetched 12 hours after their epochs. Cover every bullet of the behavior list, including: the before-cutoff and after-cutoff counting scenario with a failing pre-cutoff pair; the short-pass/long-fail scenario with four sets 3.5 days apart (window 3 chosen, 5 unsupported, 7 failed); the asymmetric propagator for the signed-side check; the cap boundary at exactly 24 hours accepted and 25 hours refused; an end-to-end pending report on two pre-cutoff sets; a fresh synthetic release (created at or after the cutoff, arc around the old synthetic epoch is fine) making the secondary check pass or fail; the doc pin (parse section 8 of docs/iss-orbit-qualification.md and require each new constant's number, and the cutoff in Zulu form, to appear there; skip only if the file is absent); and the production guard (SHA-256 of lib/features/catalog/data/services/satellite_observing.dart equal before and after the whole self-test, skipped only if the file is absent). Print the new total.

Commit scripts/ephemeris/qualify_iss_orbit.py (and the doc only if clarified): `feat(iss-orbit): score the amended criterion with a later fresh element set` with the Co-Authored-By line.
  </action>
  <verify>
    <automated>bash -c '
set -e
ISS_VENV=/private/tmp/claude-501/s/052942791630/scratchpad/venv
test -x "$ISS_VENV/bin/python" || { python3 -m venv "$ISS_VENV" && "$ISS_VENV/bin/python" -m pip install --no-index --no-deps data/reference-cache/python-wheels/*.whl; }
"$ISS_VENV/bin/python" -I scripts/ephemeris/qualify_iss_orbit.py self-test
python3 -I scripts/ephemeris/qualify_iss_orbit.py self-test
git diff --quiet ddbcd4b -- lib
grep -Fxq "  static const Map<SatelliteOrbitClass, Duration> qualifiedElementAge = <SatelliteOrbitClass, Duration>{};" lib/features/catalog/data/services/satellite_observing.dart
grep -q "^AMENDED_LIMIT_DEGREES = 2.0" scripts/ephemeris/qualify_iss_orbit.py
python3 -I -m py_compile scripts/ephemeris/qualify_iss_orbit.py
'</automated>
  </verify>
  <done>The self-test passes in both interpreters with more checks than the 77 and 76 baseline and all original checks unmodified; the amended rule counts only truth sets fetched on or after the cutoff; refusals, signed sides, the three-set rule, the short-pass/long-fail control, the secondary-check gating and the doc pin are proven; no production limit exists and lib/ is unchanged; committed alone with the trailer.</done>
</task>

<task type="auto">
  <name>Task 3: Run the real held cache once and record the status as counts and pass or fail only</name>
  <files>docs/iss-orbit-qualification.md</files>
  <read_first>scripts/ephemeris/qualify_iss_orbit.py (the compare output fields), docs/iss-orbit-qualification.md (section 8)</read_first>
  <precondition>Task 2 is committed and the self-test passes in the pinned-wheel interpreter. No capture or other network command is run in this task; the cache is read only.</precondition>
  <action>
Run `inventory` and then `compare --report` with the pinned-wheel interpreter, writing the report to a file in the scratchpad directory, never into the repository. Expect a few minutes: the Dart replay runs once per set and sign for each pair, plus the legacy replay. If `dart` reports unresolved packages, run `dart pub get --offline` first (no network). Then run `compare --require-qualified` and confirm it exits 1 unless a counting pair has genuinely produced a recorded pass.

Expected today (only two element sets, both fetched before the cutoff): exit 0 with verdict pending, zero counting pairs, one diagnostic pair (the first set against the second, reported and not counted), the secondary NASA check not run (no release created on or after the cutoff), every control passed, productionLimitEnabled false, nextDue listing 2026-12-28T03:41:02Z. If a control or the Dart replay fails, that is a tool bug: fix the tool in a separate commit, never a constant or a rule. If a third element set has since been captured by hand, the printed verdict is real counting evidence under the committed rule: record it as printed. In every case do not change 2.0 degrees, U, the cap, the instants, the cutoff, the windows or the support rule after seeing any printed angle (section 8.11, D-01); a surprising diagnostic is reported, not tuned.

Append a short dated status paragraph to section 8 of the doc (a new "Status" sub-part, after 8.11): date, element sets held, counting pairs, diagnostic pairs, the control results as pass or fail, the secondary check state, the verdict, the next earliest capture time, and the statement that no production limit is enabled and plan 17-07 Task 3 stays unrun. No angle, distance, element or epoch value. Commit only the doc: `docs(iss-orbit): record the first amended comparison as pending` with the Co-Authored-By line. Write the SUMMARY under the quick task directory but do not stage it or anything else under .planning; it records files, commands, exit codes and pass or fail, not live values.
  </action>
  <verify>
    <automated>bash -c '
set -e
ISS_VENV=/private/tmp/claude-501/s/052942791630/scratchpad/venv
S=/private/tmp/claude-501/s/052942791630/scratchpad
"$ISS_VENV/bin/python" -I scripts/ephemeris/qualify_iss_orbit.py compare --report > "$S/iss-compare-report.json"
python3 -I -c "import json,sys; r=json.load(open(sys.argv[1])); assert r[\"verdict\"] in (\"pending\",\"blocked\",\"qualified\"); assert r[\"productionLimitEnabled\"] is False; a=r[\"amendedRule\"]; [r[k] for k in (\"diagnosticPairs\",\"oemSecondary\",\"legacyOemRule\",\"nextDue\",\"elementSetsHeld\")]; assert r[\"elementSetsHeld\"]!=2 or (r[\"verdict\"]==\"pending\" and a[\"countingPairs\"]==0 and len(r[\"diagnosticPairs\"])==1 and r[\"oemSecondary\"][\"status\"]==\"not run\")" "$S/iss-compare-report.json"
rc=0
"$ISS_VENV/bin/python" -I scripts/ephemeris/qualify_iss_orbit.py compare --require-qualified > "$S/iss-compare-strict.json" || rc=$?
if [ "$rc" -eq 0 ]; then grep -q "\"verdict\": \"qualified\"" "$S/iss-compare-strict.json"; else [ "$rc" -eq 1 ]; fi
names=$(git diff --name-only ddbcd4b HEAD)
test "$(printf "%s\n" "$names" | sort | tr "\n" " ")" = "docs/iss-orbit-qualification.md scripts/ephemeris/qualify_iss_orbit.py "
git diff --quiet ddbcd4b -- lib
changes=$(git diff ddbcd4b HEAD)
if printf "%s\n" "$changes" | grep -E "^\+[^+]" | grep -Eq "[0-9]+\.[0-9]{7,}"; then echo "long decimal added"; exit 1; fi
staged=$(git diff --cached --name-only)
test -z "$staged"
'</automated>
  </verify>
  <done>One real compare --report ran on the held cache without a network request, exited 0, and printed a well-formed verdict (pending with zero counting pairs and one diagnostic pair today); compare --require-qualified exited 1 (or only exited 0 because a real counting pass is recorded); section 8 records the status as counts and pass or fail only; the whole change set is exactly the two named files; lib/ is untouched; no live value is committed; nothing is staged under .planning.</done>
</task>

</tasks>

<threat_model>
## Trust Boundaries

| Boundary | Description |
|----------|-------------|
| git-ignored cache to script | CelesTrak and NASA bytes held locally; read only here, judged by the current checks, digest-verified |
| script stdout to committed files | Live-derived angles are printed locally and must not be copied into the doc, the SUMMARY or code |
| rule text to score | The amended constants must exist in a commit before any real score reads them |
| script to app | The tool must never write to lib/ or enable the age map |

## STRIDE Threat Register

| Threat ID | Category | Component | Severity | Disposition | Mitigation Plan |
|-----------|----------|-----------|----------|-------------|-----------------|
| T-17-11 | Tampering | Amended constants (2.0 degrees, U, cap, cutoff) tuned after a score | high | mitigate | Task 1 commits section 8 alone before any run; Task 2 pins constants and checks them against the doc text in the self-test; Task 3 forbids changing any constant after seeing a printed angle; 8.11 change control |
| T-17-12 | Information disclosure | Live-derived values in committed files | medium | mitigate | Seen-first disclosure names results without values; Task 3 records counts and pass or fail only; the verify steps scan the added lines for long decimals and restrict the change set to two files |
| T-17-13 | Elevation of privilege | A production ISS age limit enabled by this work | high | mitigate | lib/ untouched (diff against ddbcd4b), qualifiedElementAge line asserted unchanged, the self-test hashes satellite_observing.dart before and after, every report carries productionLimitEnabled false, enabling stays plan 17-07 Task 3 after a recorded pass and owner authorisation |
| T-17-14 | Spoofing | A stale or same-day element set posing as fresh truth, or counting data seen when the rule was set | high | mitigate | check_pair refuses same date, under 72 hours, over-cap truth and over-cap older set; only truth sets fetched on or after 2026-12-28T03:41:00Z count; pre-cutoff pairs are diagnostics that cannot veto or qualify |
| T-17-15 | Denial of service | A request to CelesTrak or NASA breaking their usage terms | medium | mitigate | No capture command is run, the cache is read only, no network step exists in any task or verify command |
| T-17-SC | Tampering | npm/pip/cargo installs | high | mitigate | No package is added. The only install is the conditional offline rebuild of the existing scratch venv from the repository's digest-pinned local wheels with --no-index --no-deps, after checking the digests against scripts/ephemeris/README.md; no registry is contacted |
</threat_model>

<verification>
- `git diff --name-only ddbcd4b HEAD` lists exactly docs/iss-orbit-qualification.md and scripts/ephemeris/qualify_iss_orbit.py; `git diff --quiet ddbcd4b -- lib` passes.
- Sections 1 to 3 of the doc are byte-identical to ddbcd4b; section 8 exists and carries each constant of the script as the same number.
- The self-test passes with system python3 and with the pinned-wheel interpreter, with more checks than the 76 and 77 baseline.
- One real `compare --report` exits 0 with a well-formed verdict; `compare --require-qualified` exits 1 unless a genuine counting pass exists.
- Three commits, each ending with the Co-Authored-By line; nothing under .planning or CLAUDE.md staged; nothing pushed.
</verification>

<success_criteria>
The owner's delegated amendment is written, committed before any score, and implemented: a use-based 2.0 degree ISS-only bar, a second reference method from a later fresh element set with a stated and bounded truth uncertainty, the NASA OEM kept as a secondary check only when a fresh release exists, every other rule kept, only data captured on or after 2026-12-28T03:41:00Z able to qualify, and no production limit enabled. The next owner action is the third capture on or after 2026-12-28T03:41:02Z, then `compare --report`; plan 17-07 Task 3 stays unrun until a recorded pass and the owner's ISS-only authorisation.
</success_criteria>

<output>
Create `.planning/quick/261225-cud-phase-17-iss-gap-closure-d-02-amended-us/261225-cud-SUMMARY.md` when done (not staged, not committed).
</output>
