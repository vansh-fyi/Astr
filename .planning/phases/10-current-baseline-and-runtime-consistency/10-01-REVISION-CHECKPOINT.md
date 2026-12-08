---
phase: 10-current-baseline-and-runtime-consistency
plan: "01"
status: checkpoint
gate: blocking
checkpoint_type: human-verify
tasks_implemented: 2
tasks_total: 2
approval_pending: true
updated: 2026-11-01
---

# Revised cloud tracer — owner review pending

**Latest:** `10-01-INLINE-CHECKPOINT.md` supersedes this red/button-sized Retry revision with natural inline Space Grey recovery, 27 passing tests and exact stable geometry. Approval remains pending.

This supersedes the original skeleton presentation/evidence in `10-01-CHECKPOINT.md`. Both tasks and owner feedback are committed. No completed SUMMARY is written; dependent plans must wait for tracer approval. Do not re-execute production work.

## Revised commits

- `a982a9f`: RED test for actionable cloud recovery.
- `231710e`: shared spinner, dimmed error track, factual cause and real app Retry.
- `7d1c4d0`: React/Flutter/docs/playground/source parity, including minimal shared AppSpinner prerequisite.
- `862d38f`: revised evidence ledger.

Original commits remain `6773fb2`, `ee5e458`, `cf77442`, `c68b64f`. App/site commits remain separate; no `.planning`/root `CLAUDE.md` staged. Shared files were staged selectively to preserve unrelated owner edits. Only the existing AppSpinner export and its exact CSS dependency were committed from `app-foundations.tsx`; the owner's remaining foundation exports remain in the working tree. No dependency installs, messages, deployments, push or account actions.

## Behaviour and API changes

- Loading now uses shared `AstrSpinner`/`AppSpinner` (13 ring/2 stroke, accessible “Loading”), static under reduced motion. The cloud-only skeleton is removed.
- Error removes data fill, keeps the empty track at `Mag.m2`/`--mag-2`, and shows factual problem text plus underlined Retry in `AstrRoles.error`/`--c-error`. No exclamation mark. Retry has a 55 hit target, keyboard focus, hover/pressed treatment and disabled state without a callback; it is a button action styled as a hyperlink.
- `AstrCloudBar.onRetry` and `AstrConditionsCard.onCloudRetry` are optional `VoidCallback`s. React exposes matching `onRetry`/`onCloudRetry` and composite `cloudState`/`cloudMessage`. Nullable cloud values remain unchanged.
- ConditionsCard invokes the real `WeatherNotifier.refresh`. Typed timeout/cache/server causes map to factual copy; unknown causes say “Weather unavailable”. Refresh starts async loading with retained data, refreshes the selected cached repository when applicable, then invalidates hourly data/self. Errors remain in async state.
- `weatherInputStateProvider` now treats refreshing errors without valid data as pending; matching valid data stays quiet. The original `ObserverInputKey`/`CurrentInput<T>` contract, first-frame A→B removal and late-A guards are preserved; see original checkpoint for exact fields/constructors.
- The live React playground demonstrates its Retry callback by revealing its selected example percentage; it explicitly does not fetch weather. App tests use the real notifier and controlled repository to prove an actual second fetch.

## Final verification for this revision

| Check | Actual result | Evidence |
| --- | --- | --- |
| Focused Flutter tests | **26 passed; zero failures/skips** | `/tmp/10-01-revision-green.log` |
| Focused analysis | **4 existing info findings; zero introduced findings/errors** | `/tmp/10-01-revision-analysis.log`; baseline `/tmp/10-01-baseline-analysis.log` |
| Installed TypeScript compiler | Passed | `/tmp/10-01-revision-tsc.log` |
| ESLint | Passed | `/tmp/10-01-revision-lint.log` |
| webpack | Passed | `/tmp/10-01-revision-webpack.log` |
| Turbopack | Passed | `/tmp/10-01-revision-turbo.log` |
| Static website check | Passed, 47 source copies match | `/tmp/10-01-revision-check.log` |
| Production HTTP | All registered pages 200; Chrome console/server clean | `/tmp/10-01-revision-http.log` |
| Root static check | Passed, including tracked-font check unavailable in scratch | `/tmp/10-01-revision-root-check.log` |
| Mirror/whitespace | Canonical/app widget files identical; diff check passes | Token-mirror test, `cmp`, `git diff --check` |

Tests prove timeout → real Retry method → **second repository fetch** → pending shared spinner → recovered measured 0%. Earlier A→B/late-A/quiet-refresh tests still pass. Error track and Retry are tested at narrow width/200% text under actual Red Mode; shared loading/reduced-motion semantics pass. The revision RED record `10-01-revision-red-evidence.json` received RED_EVIDENCE_OK; its ignored TAP adapter runs the actual Flutter target. Original RED evidence is retained too.

Initial broad analysis previously reported 1,356 findings/zero errors in `/tmp/10-01-analysis.log`; this is not a clean whole-project or final full-suite claim. No app-wide full-suite run was performed for the revision.

## Review environment and visuals

**http://127.0.0.1:3119/components/cloud-bar** serves the revised scratch production build. Select Loading, Data and Error; Retry demonstrates callback recovery. Own server is retained for review; do not stop owner servers. Builds used `/tmp/astr10-01/website`, not the owner's `.next`.

Reviewed screenshots: `/tmp/10-01-revision-desktop-loading.png`, `desktop-error.png`, `narrow-error.png`, `text200-error.png`, `reduced-loading.png`, `focus.png` (all share `/tmp/10-01-revision-` prefix). Desktop width 1440/narrow390; text-only 200% preserves fixed spacing tokens. `/tmp/10-01-revision-visual.json` records spinner13×13, visible empty error track opacity0.3981=m2, underlined Retry55×55 minimum, uncut large-text action, reduced animation none, keyboard Enter recovery and zero JS errors. Original skeleton screenshots are superseded.

## Remaining limits and gate

Live simulator first-frame review, live Red Mode visual review and owner mobile acceptance remain unrun/open (WINDOWS entries1/2). Flutter tests are not live/device visual acceptance. No physical-device, scientific-accuracy, release timing/memory, signing or full-suite qualification is claimed. Account-specific access/testing facts remain unknown in `docs/phase-10-reconciliation.md`.

Owner feedback requested this revision; it did not approve the revised result. The synthesized tracer human-check remains pending under `.agents/gsd-core/references/checkpoints.md` (“Tracer feedback gate (#3299)”) and `execute-plan.md`: auto advance is false and tracer verification includes a human-check. Await **approved** or concrete issues. After approval use a continuation to verify all eight commits/evidence, create normal SUMMARY and centrally update phase progress. Do not expand or create a completed SUMMARY before approval. Metadata commits intentionally skipped under `commit_docs=false`/repository policy.
