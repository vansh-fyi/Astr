---
phase: 17-iss-tracking-in-objects
plan: "10"
subsystem: release-audit
tags: [iss, acceptance, provider-policy, d-04, d-02, documentation, website, halted]

requires:
  - phase: 17-iss-tracking-in-objects
    provides: "17-05 visibility science, 17-06 components, 17-08 projection and 17-09 route. 17-07 is HALTED: no ISS element-age limit is qualified. 17-08 to 17-10 were built behind that hold on the owner's standing instruction"
provides:
  - "Source-backed ISS section reconciled with the real state: the shipped route shows only the unavailable state; qualified examples are made-up and test-only"
  - "Task 2 recorded as KEEP-STOPPED (no provider permission); the production 500/503 retry was not enabled"
  - "Release audit and resume steps in the session handoff, runtime contract and catalogue specification"
affects: [iss-orbit-age-limit, d-04-provider-permission]

estimate:
  tokens: 18000
  raw_tokens: 18000
  tasks: 3
  confidence: low
actuals:
  tokens: 6900  # chars/4 over the 27536-byte diff of the plan's three commits (docs and website copy only)
  tasks: 2  # Task 1 done; Task 2 recorded (no commit); Task 3 partly (checks and records, enabling step skipped by design)
  commits: 3
plan_head_before: 6d89522fe065f754e91c4947eb6f434ed358aab6
plan_head_after: 1968b27cf213d9ac1d5f924cc1f318f89a96f2df
commits: 3

tech-stack:
  added: []
  patterns:
    - "an open gate is recorded as open in every document that names the feature, never rounded up by passing tests"

key-files:
  created: []
  modified:
    - docs/catalogue-spec.md
    - docs/orbit-provider-contracts.md
    - docs/runtime-contracts.md
    - docs/session-handoff.md
    - website/content/planets-sky.mdx
    - docs/twilight-and-iss.md  # on disk only: the file is untracked and git-ignored, so it is not in any commit

key-decisions:
  - "17-10 Task 2: KEEP-STOPPED. No written CelesTrak clarification and no owner-approved reading of the published policy exists; an owner preference is not provider permission. No message, no live request. CelestrakRecoveryPolicy.investigationOnly stays the only policy named outside the client"
  - "17-10 Task 3: the enabling step is skipped. catalogue_observing_provider.dart is unchanged"
  - "17-10: no element-age limit enabled or assumed; no requirement marked complete; phase acceptance OPEN"
  - "17-10: docs/twilight-and-iss.md was updated on disk but not force-added: it was never tracked, and adding a whole owner file to history was not part of the plan"

requirements-completed: []  # ISS-01 to ISS-04 NOT marked: acceptance is open

coverage:
  - id: D1
    description: "Website ISS science section, evidence table and open items agree with the real state; withheld example named; links to the made-up component examples"
    requirement: ISS-03
    verification:
      - kind: other
        ref: "website tsc, lint, build, build:turbo, check all exit 0; headless Chrome captures of /planets-sky at 500 and 1440 wide viewed"
        status: pass
    human_judgment: false
  - id: D2
    description: "Independent replays of the ISS visibility vectors (Python with pinned CSPICE and ERFA, TypeScript, Dart) and source copies"
    requirement: ISS-03
    verification:
      - kind: other
        ref: "generate_iss_visibility_reference.py --check (venv), check-iss-visibility.mjs, iss_pass_visibility_test.dart (39), sync-source.mjs --check (130)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Provider disposition for the 500/503 retry (D-04)"
    requirement: ISS-04
    verification:
      - kind: other
        ref: "orbit_provider_client_test.dart 63 passed (fake clocks only)"
        status: pass
    human_judgment: true
    rationale: "Test success is not permission. The disposition is keep-stopped; D-04 stays open until CelesTrak or an owner-approved policy reading is written down"
  - id: D4
    description: "Phase release acceptance (D-02 age limit, D-04, height evidence, device, screen reader, Red Mode, reduced motion)"
    requirement: ISS-04
    verification: []
    human_judgment: true
    rationale: "Open gates listed below. flutter analyze lib exits 1 on pre-existing findings; the prod HTTP check and every device gate were not run"

duration: not measured
completed: 2026-12-21
status: halted
---

# Phase 17 Plan 10: ISS release audit Summary

**Docs, the sky page and the handoff now say exactly what is true: the ISS Objects route exists, the shipped app shows only `--:--` and "Orbit accuracy not yet verified", every qualified screen is made-up and test-only, the 500/503 retry stays stopped, and Phase 17 acceptance is OPEN. Plan halted by design at the open gates; no requirement is marked complete.**

## Status

`halted`, a designed stop at open gates, not a failure. Task 1 is done and committed. Task 2 (checkpoint:decision) was resolved by the dispatch's conservative rule as **keep-stopped**. Task 3 ran every check it could and recorded the results, but its enabling step is skipped and the phase cannot be accepted. 17-07 and 17-10 are left unchecked in ROADMAP.md.

## Task Commits

1. **Task 1 (tracer): publish one source-backed, explicitly withheld ISS example**
   - `cf2c0c0` docs (root): acceptance entry in `docs/catalogue-spec.md`
   - `2fbd5be` docs (website): `website/content/planets-sky.mdx`
2. **Task 2 (checkpoint:decision): keep-stopped.** No commit of its own; the disposition is written in `docs/orbit-provider-contracts.md`.
3. **Task 3 (auto): audit and records** - `1968b27` docs (root): provider contracts, runtime contracts, session handoff.

No `.planning` file and no `CLAUDE.md` was staged. Nothing was pushed. No metadata commit (per the dispatch). The root and website commits are separate.

## Affected Documentation and Surfaces

| Surface | Change |
|---|---|
| Specification | `docs/catalogue-spec.md`: stale "no screen yet" lines corrected, new ISS acceptance entry (open). `docs/twilight-and-iss.md`: delivery status paragraph (on disk only, see Deviations) |
| Website page | `planets-sky.mdx`: route status in What is computed, Object families row, the cards' caveat, new "What the station's route shows today" (the withheld example, links to List row and Readout pages), a blocked ISS element-age row, and open items for the blocked comparison, the refusals and the screens |
| Component or API pages | none changed (no component changed; 17-09 already documented them) |
| Code and manifest copies | none changed; `sync-source.mjs` copied 130 and `--check` matched 130 |
| Visual surface | the website sky page (viewed); the app route (test-engine renders, viewed) |
| Provider/runtime docs | `orbit-provider-contracts.md` (keep-stopped, resume rule), `runtime-contracts.md` (audit bullet), `session-handoff.md` (Phase 17 section) |

## Checks Actually Run

| Check | Result |
|---|---|
| `generate_iss_visibility_reference.py --check` (system Python) | exit 0; 21 signal and orbit cases match; reference cases **not recomputed** (erfa and spiceypy absent) |
| Same in the pinned-wheel scratch venv (`.../scratchpad/iss-ref-venv`, from 17-07) | exit 0; "Reference cases recomputed and matching" |
| `node website/scripts/check-iss-visibility.mjs` | exit 0; 21 cases (13 likely, 7 not likely, 1 unknown) |
| `iss_pass_visibility_test.dart` | 39 passed (largest differences: 0.011 s intervals, 0.00001 km station) |
| `orbit_provider_client_test.dart` | 63 passed (fake clocks; not permission) |
| `flutter test --no-pub test/features/astronomy test/features/catalog test/core/engine` | 1172 passed, 0 failed (engine alone: 265 passed) |
| `flutter analyze lib` | **exit 1**: 516 findings, 0 errors, 21 warnings. None on a line Phase 17 wrote (blame checked on `catalogue_release_reader.dart` and `i_observing_ephemeris.dart`, the only Phase 17-touched files with findings). The plan's command cannot pass until they are cleared |
| `node website/scripts/sync-source.mjs` and `--check` | ok, 130 copies match (re-run after the doc edits) |
| Website `tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check` (serialised; no website dev server was running: the process on port 3000 is another project's) | all exit 0 |
| **`npm run check -- --http prod`** | **NOT RUN.** It requests the production site; this run's rule is no production request |
| Device, simulator, VoiceOver, TalkBack, real Red Mode, real reduced motion | **NOT RUN.** None available |

## Screenshots and what they showed

Real renders, scratchpad `17-10/web` and `17-10/app` (a reboot or cleanup can remove them). I viewed the ones named.

**Website** (headless Chrome on `next start`, own port, stopped afterwards; 500 and 1440 wide, no page overflow: scrollWidth equals clientWidth in both, 0 console errors): the new "What the station's route shows today" subsection, the evidence table with the new blocked row, and the open-items list. Viewed: narrow subsection and table rows, desktop subsection and open-items list. Text wraps, the `--:--` code chip and the Pill link read correctly, the table stacks at narrow width. Captures were re-taken so `17-10/web` holds all of them.

**App route** (Flutter **test-engine** renders of the real `ObjectDetailScreen` with the app's Satoshi and Inter fonts; **not a device or simulator**; icon glyphs draw as boxes, the tabler icon font is not loaded in the test engine). A temporary capture test made them and was deleted; the working tree is clean:
- App as shipped, 390 and 1200 wide: `--:--` in every cell, one pill "Orbit accuracy not yet verified", no pass rows, no orbit details. The test asserts the transport was asked nothing.
- Qualified (made-up element set, test-only age window), 390 and 1200: next pass 04:39, 14 degrees, ESE, position, six pass rows with one open (six cells), "Show all passes", orbit epoch and fetch time, manoeuvre note, "Brightness unknown" pill. No overflow.
- 150 percent text at 390; 200 percent at 320; Red Mode.
- **Findings:** at 320 wide and 200 percent text the title breaks inside words ("Inter / natio / nal / Spac / e / Statio / n"), legible but poor, and the NORAD line splits too. The station shows the **Sun picture** as its artwork, with the generic `Satellite` pill and `Distance N/A` (pre-existing, logged). In Red Mode the outline "Show all passes" is dim but readable.
- **Semantics dump** (test engine, not a screen reader): headers flagged, values spoken in full ("14 degrees", "east-south-east", "Saturday 19 December at 04:39"), pass rows are buttons with an expanded state, one live region ("Brightness unknown"), position cells not live. The pass-row label repeats its date once ("Show pass details for Sat 19 Dec, 04:34 / Sat 19 Dec, 04:34 / ...").

## Deviations from Plan

**1. [Checkpoint rule] Task 2 resolved as keep-stopped** by the dispatch's instruction; Task 3's enabling step skipped. `catalogue_observing_provider.dart` is in the plan's file list and is unchanged. Verified: no file under `lib/` other than the client names `CelestrakRecoveryPolicy`.

**2. [Skipped check] `npm run check -- --http prod`** was not run, as directed.

**3. [Not applicable as written] `flutter analyze lib` exits 1** on pre-existing findings. Reported, not fixed (scope boundary). Logged in `deferred-items.md`.

**4. [Choice] `docs/twilight-and-iss.md` is not committed.** It is git-ignored and was never tracked; the edit (a delivery-status paragraph) is on disk only. Forcing the whole owner file into history was not in the plan. Say if you want it tracked.

**5. [Interpretation] "Replay the same vectors"** used the 17-07 scratch venv for the CSPICE and ERFA recomputation, because the system Python has neither wheel; its own message says so. Nothing was installed.

**6. [Order] The plan's "app then website" commit order** is kept per task: root `cf2c0c0`, website `2fbd5be`, root `1968b27`. Root and website files are never in the same commit.

**Total deviations:** none were auto-fixed code changes. The plan changed no code.

## Known Stubs

None. Nothing was hard-coded; the unavailable state is the real typed refusal of the provider.

## Threat Surface

T-17-10 mitigated: no raw or restricted asset, element value, digest or user coordinate was added to a committed file (the plan's diff is prose and a table; the held-evidence statement is pass/fail only). T-17-SC: no package was added. No new endpoint or request: no provider or Astr endpoint was contacted this run.

## Open Gates (what blocks phase acceptance)

| Gate | State |
|---|---|
| D-01/D-02 element-age limit | **Open.** 17-07 halted: no bound on the NASA reference uncertainty, 1 of 3 element sets, held set over 0.25 degrees inside 1 day with `U` = 0. No limit exists or was assumed |
| D-04 production 500/503 retry | **Open, keep-stopped.** No written CelesTrak clarification; no owner-approved reading. Nothing sent |
| ISS-01 to ISS-04 | Not marked complete |
| Height evidence | Seven sites, 30 m against a 100 m budget: a check, not a bound |
| Device, VoiceOver, TalkBack, Red Mode, reduced motion on the real route | Not run |
| `npm run check -- --http prod` | Not run |
| A person's review of wording and layout; 17-08 choices (cloud basis, cadence, window roll) | Not done |
| `flutter analyze lib` | Exit 1, 516 pre-existing findings |
| UI-SPEC "paused until the app is updated" line | Still needs correcting (17-04 gate 2) |
| Visibility vs an actual sighting | Never compared |

## How to Resume

1. Hand-run the captures of `docs/iss-orbit-qualification.md` section 5, get a bound on `U`, and take the owner's D-02 decision (keep 0.25 degrees, change the rule in writing before scoring, or withhold predictions and close ISS-04 as not offered).
2. With a recorded pass and the owner's ISS-only authorisation: 17-07 Task 3, re-summarise 17-07 as complete, re-verify 17-08 to 17-10.
3. Get CelesTrak's written clarification, or write an owner-approved reading of the policy in `docs/orbit-provider-contracts.md`; only then choose the automatic policy in `orbitProviderClientsProvider` and remove the test-only marker.
4. Run the route on a device (VoiceOver, TalkBack, Red Mode, reduced motion, 200 percent text on a narrow phone). Decide the title wrapping at 320/200 percent and the station artwork.
5. Run `npm run check -- --http prod` when a production request is allowed. Clear or accept the `flutter analyze lib` findings.
6. Re-run 17-10 Task 3, then `/gsd-verify-work`.

## Next Phase Readiness

Phase 17 is not ready to close. Everything buildable behind the holds is built and recorded; the remaining work needs the owner, a provider answer or a device.

---
*Phase: 17-iss-tracking-in-objects*
*Halted: 2026-12-21*

## Self-Check: PASSED

Commits `cf2c0c0`, `2fbd5be` and `1968b27` are ancestors of HEAD; `git rev-list --count 6d89522..HEAD` is 3 and the tree was clean after the last commit. The files named under key-files exist; `17-10-SUMMARY.md` is the only new file and stays unstaged.
