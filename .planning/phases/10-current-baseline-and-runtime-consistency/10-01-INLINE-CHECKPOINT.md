---
phase: 10-current-baseline-and-runtime-consistency
plan: "01"
status: checkpoint
gate: blocking
checkpoint_type: human-verify
approval_pending: true
updated: 2026-11-01
---

# Latest cloud tracer — neutral inline Retry

**Current latest:** `10-01-INFO-CHECKPOINT.md` adds the existing decorative circled-info icon, f8 within the pair and f21 before Retry; 28 tests and all six website checks pass. Approval remains pending.

Supersedes the prior red/button-sized Retry in `10-01-REVISION-CHECKPOINT.md`. The owner's additional feedback is implemented directly in the shared components. No completed SUMMARY or phase expansion before approval.

Latest commits: `a09a74c` (layout RED), `1a0fc3a` (Flutter/app inline neutral recovery), `f10a89f` (website/canonical/docs parity), and the following `docs(10-01): record inline cloud layout acceptance evidence` commit. Earlier scientific input guard and actual Retry refetch commits remain intact; see the two historical checkpoint records for public provider APIs and initial commits.

Retry is natural underlined text: **no minimum layout width/height, padding, container box or filled hover/pressed state**. Problem text uses `AstrRoles.muted`/`--c-muted`; link uses `AstrRoles.text`/`--c-text`. Red is reserved for critical errors, not this unavailable-weather message. Focus, text hover/pressed/disabled and keyboard activation remain. Web expands a transparent pseudo-element pointer area to 55×55 without changing layout. Flutter uses its existing semantic/keyboard pressable at the natural inline footprint; the existing AstrHitTarget enlarges layout, so it is deliberately not used for this owner-directed inline exception.

Shared spinner, static reduced motion, empty error track at m2, typed factual causes, real WeatherNotifier.refresh/repository fetch, first-frame A→B/late-result guard and quiet same-input refresh remain unchanged. Long text may wrap naturally; Retry no longer forces a 55-high row.

## Verification

- **27 focused Flutter tests passed**, zero failures/skips: `/tmp/10-01-inline-green.log`. New layout test compares Data/Loading/Error and enabled/disabled Retry at fitting width; equal dimensions. Existing narrow/200%/Red Mode, spinner, dim-track, real second fetch/recovery and selection-race tests pass.
- Focused analysis: **4 baseline info findings, zero introduced findings/errors**, `/tmp/10-01-inline-analysis.log`; compare `/tmp/10-01-baseline-analysis.log`.
- All six ordered website checks passed in scratch: `/tmp/10-01-inline-{tsc,lint,webpack,turbo,check,http}.log`. HTTP includes all registered pages 200 and Chrome console/server clean. Root static check `/tmp/10-01-inline-root-check.log` also passes, including tracked-font checks. 47 source copies match; canonical/app widgets byte-identical; `git diff --check` passes.
- Layout RED actual assertion failed on button-sized error row and received RED_EVIDENCE_OK: `10-01-inline-red-evidence.json`. Ignored TAP adapter runs the real Flutter target.
- Browser JSON `/tmp/10-01-inline-visual.json`: Data=Loading=Error=**75.203125 high**, same without Retry; visible link **31×23**, transparent web pointer target55×55; outside-text pointer activation and keyboard Enter both work; spinner13×13, reduced animation none, empty error track opacity0.3981=m2, no JS errors.

## Review

**http://127.0.0.1:3119/components/cloud-bar** serves the latest scratch production build. Owner server/output untouched; own review server retained.

Reviewed screenshots: `/tmp/10-01-inline-loading-final.png` (new filename, fonts ready/two frames, full nav/text visible), `/tmp/10-01-inline-desktop-error.png`, `/tmp/10-01-inline-narrow-error.png`, `/tmp/10-01-inline-text200-error.png`, `/tmp/10-01-inline-reduced-loading.png`, `/tmp/10-01-inline-focus.png`. Desktop1440/narrow390; 200% changes text only. Older loading-path cache/render artifact is superseded by the new final filename.

Live simulator first-frame, live Red Mode visuals and owner mobile acceptance remain open (WINDOWS1/2). Automated Red Mode/large-text tests are not device visual acceptance. Full suite, physical-device/release/science/signing qualification not claimed. Account-specific facts remain unknown. No `.planning`/root `CLAUDE.md` staged; app/site commits separate; unrelated owner changes preserved.

The tracer human-check remains pending under the executor workflow (auto advance false, tracer includes human-check). Await **approved** or concrete issues. After approval use a continuation, verify commits/evidence and approval, write normal SUMMARY, then centrally update progress and continue dependency order. Metadata commit intentionally skipped with `commit_docs=false`.
