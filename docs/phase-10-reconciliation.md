# Phase 10 reconciliation and evidence

Updated 2026-11-01. This ledger separates implementation, automated checks and visual/device acceptance. It is not a release qualification claim.

## Current baseline

JPL DE442s is active; Swiss Ephemeris is removed. Fourteen design-system migration plans were completed at `89bc56f`. That migration's 887 passing tests, 12 skips and zero analysis errors are historical evidence, not a new full-suite run. Shared observer selection, observing-night handling and weather/zone envelopes already exist. Phase 10 extends remaining consumers from that baseline. Mobile visual acceptance remains open in `.planning/WINDOWS.md` entry 1; physical-device release qualification belongs to Phase 20.

The working tree contains an owner-authored documentation/component pass, including untracked React primitives, component pages/routes and source-manifest changes. These are authored sources, not generated junk. Preserve them; their presence is not acceptance of the entire pass. Science/model/corpus completion is not implied by presentation tests.

## Plan 10-01 delivery map

| Feature | Authoritative page | Actual React/CSS | Canonical Flutter and app | Runtime/source mirror | States and evidence |
| --- | --- | --- | --- | --- | --- |
| Cloud value | `website/content/components/cloud-bar.mdx` | `AppCloudBar` in `app-widgets.tsx`; `.app-cloudbar-placeholder` in `app-ui.css`; working cloud-bar playground | `website/content/flutter/astr_widgets.dart` → byte-identical `lib/core/design/astr_widgets.dart` | `ConditionsCard` and `weather_provider.dart`; generated copies in `website/content/source/` | Measured data, genuine 0%, pending new input, local error; 21 focused widget/mirror/Red Mode tests pass |
| Scientific input guard | This ledger and `runtime-contracts.md` | Component receives a value/state; no PWA data service introduced | `ObserverInputKey` / `CurrentInput<T>` in `lib/core/providers/observer_input_provider.dart` | Registered in source manifest and copied by sync | First B frame removes A; late A cannot appear under B; matching-input refresh stays quiet |
| Baseline and platform inventory | This ledger, `runtime-contracts.md`, `session-handoff.md` | No new account or submission UI | No account or signing changes | Separate scoped nonwebsite and website commits | Official prerequisites below; account-specific access remains unknown |

`ObserverInputKey` contains `latitude`, `longitude`, `model`, optional `instant`, `intervalEnd` and `identity`. `fromContext` converts supplied times to UTC. Include only relevant scientific dependencies: location-only/identity-only facts need not change with time. Hourly weather uses `weather-hour-v1` and the start of the selected UTC hour; name resolution and ordinary minute ticks do not invalidate that hour. This model identifier versions the presentation calculation, not the upstream dataset.

`CurrentInput<T>` has `pending(key)`, `ready(key, value)` and `failed(key, error)` constructors; exposes `key`, `value`, `error`, `isLoading`, `hasValue`, `hasError`; `forKey(current)` returns pending unless the non-null key matches. It does not replace `DataEnvelope` or remove repository provenance. `weatherInputResultProvider` captures the key before awaiting `weatherProvider.future`; `weatherInputStateProvider` compares it with the current synchronous key before retention. Other consumers are intentionally unchanged until their later Phase 10 plans.

The cloud APIs accept null when loading/unavailable; a data value is a measured percentage. Loading removes the proportional fill immediately, shows a neutral f55×f13/f5 value block alternating text at m5/m4, and exposes “Cloud cover loading”. Reduced motion holds the m5 block still. Ordinary refreshes do not add Updating/stale notices. The API/playground/examples and source tabs describe the implementation above.

## Fresh verification — 2026-11-01

| Check | Actual result | Evidence |
| --- | --- | --- |
| Focused Flutter tests | 21 passed, no failures/skips | `/tmp/10-01-green.log`: ConditionsCard, Astr widgets, token mirrors and existing Red Mode components |
| TDD RED | Real first-B-frame assertion failed on retained A=25%; RED committed `6773fb2` | Full TAP record persists in `.planning/phases/10-current-baseline-and-runtime-consistency/10-01-red-evidence.json`; GSD classifier returned RED_EVIDENCE_OK; the TAP adapter executes the actual Flutter target |
| Focused Flutter analysis | Four pre-existing info findings, zero errors and zero introduced findings | `/tmp/10-01-focused-analysis.log`; comparison at pre-production `6773fb2` in `/tmp/10-01-baseline-analysis.log` with identical lint configuration |
| Whole lib/test analysis | 1,356 findings, zero errors; broad existing lint debt remains | `/tmp/10-01-analysis.log`; not a clean-analysis claim |
| TypeScript | Passed using installed compiler | `/tmp/10-01-tsc.log` |
| ESLint | Passed | `/tmp/10-01-lint.log` |
| webpack build | Passed | `/tmp/10-01-webpack.log` |
| Turbopack build | Passed | `/tmp/10-01-turbo.log` |
| Static website check | Passed: immutable tokens, source consistency, excerpts and other existing checks | `/tmp/10-01-check.log`; root `/tmp/10-01-root-check.log` also verifies tracked-font rules unavailable in the scratch copy |
| Production HTTP check | All registered pages return 200; Chrome console and server checks recorded by the required checker | `/tmp/10-01-http.log` |
| Source/mirror parity | 47 registered source copies match; canonical/app widgets byte-identical | Sync script, static checks and token-mirror test |
| Whitespace | `git diff --check` passed before scoped commits | Working-tree check, not a claim about uninspected history |

Website verification runs in `/tmp/astr10-01/website` with its own cloned dependencies/build output. It does not build into the owner's `.next`. The production checker owns its server at port 3107; the separate screenshot server uses port 3119. Stop only servers this execution started. Temporary logs/screenshots may disappear after restart; their absence is not a new pass.

## Visual evidence and limits

Headless Chrome screenshots were captured and reviewed at desktop width 1440 and narrow width 390: `/tmp/10-01-cloud-desktop.png`, `/tmp/10-01-cloud-narrow.png`, `/tmp/10-01-cloud-reduced.png`, `/tmp/10-01-cloud-text200.png`, `/tmp/10-01-cloud-error.png`. `/tmp/10-01-visual.json` records the exact 55×13 placeholder bounds, non-transparent background, reduced-motion animation `none`, keyboard activation and no page errors. The 200% image scales text while preserving the system's fixed spacing tokens. An earlier whole-root scaling experiment also scaled spacing and was superseded by this text-only check.

The pending percentage region and neutral track fit in the reviewed narrow and large-text component. Keyboard Enter changes the focused Data control; Error displays “Weather unavailable”. Flutter tests verify loading semantics under the actual Red Mode overlay at 200% text and reduced motion. These tests are not a visual Red Mode screenshot or physical-device acceptance.

**Open:** live simulator first-frame selection behaviour, live Red Mode visual review and owner mobile visual acceptance were not run. No physical Android/iOS model or hardware has been observed. No new release timing, memory, scientific accuracy or signing qualification is claimed. The app-wide full test suite was not rerun for this slice. In-scope design improvements remain part of verify-work in the same session with corresponding docs/code/checks; no separate fix-planning cycle is introduced.

## Early platform and testing prerequisites

Official sources checked 2026-10-31; inventory recorded 2026-11-01. These are public prerequisites, not evidence of this owner's accounts.

| Platform | Public prerequisites | Account-specific facts |
| --- | --- | --- |
| Apple | Apple Account with two-factor authentication; legal majority; legal identity/contact details. Organisation enrolment additionally requires legal-entity/authority checks and D-U-N-S where applicable. [Apple enrolment](https://developer.apple.com/programs/enroll/) | Account, membership, organisation/individual type, permissions, verified identity, App Store Connect app/signing access and supported test devices: unknown |
| Google Play | Google Account; age 18 or older; developer agreement; one-time USD 25 registration; personal/organisation account and identity verification. New personal developers also verify access to an Android device through the Play Console mobile app. [Play registration](https://support.google.com/googleplay/android-developer/answer/6112435?hl=en) | Account access/type/creation date, completed identity/device verification, Play Console permissions and Android device models: unknown |
| Google personal-account production access | For personal accounts created after 2023-11-13: closed test with at least 12 testers continuously opted in for 14 days, followed by an application for production access. This is not automatic production approval or a universal rule for every account date/type. [Testing requirement](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en) | Applicability, tester pool, opt-in duration, testing feedback and production access: unknown |

No secrets requested or recorded. No accounts created, messages sent, access inferred, deployments made or submissions attempted. Account/testing unknowns do not block this local runtime slice; they remain prerequisites for later release work.
