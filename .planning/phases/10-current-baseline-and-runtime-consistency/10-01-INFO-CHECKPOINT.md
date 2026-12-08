---
phase: 10-current-baseline-and-runtime-consistency
plan: "01"
status: approved
gate: blocking
checkpoint_type: human-verify
approval_pending: false
approval_response: "perfect, go ahead"
updated: 2026-11-01
---

# Latest cloud tracer — grouped library circled-info icon

Supersedes the presentation/evidence in `10-01-INLINE-CHECKPOINT.md`. **Approved:** owner responded “perfect, go ahead” to this final presentation. Closed in `10-01-SUMMARY.md`; this record is retained as evidence, not a pending gate.

Latest commits: `93081e0` (RED icon/group-spacing test), `462db3d` (app/canonical library icon grouping and MIT attribution), `b984e19` (shared web Glyph and spacing/docs/license parity), `5260c61` (evidence ledger). Earlier scientific-input guard, neutral inline Retry, dimmed track, shared spinner and real-refresh functionality are retained.

**Actual tokens:** decorative `CupertinoIcons.info_circle` at f13; **f8** between icon and message; **f21** between the information pair and Retry. Inner spacing is tighter and a Fibonacci step is skipped between separate groups. Flutter uses ExcludeSemantics; web shared Glyph uses aria-hidden. Neutral Space Grey roles remain; no extra button sizing/fill or new row height at fitting width. Long text wraps naturally.

The web info-circle path is the exact outline from installed cupertino_icons1.0.8 font U+F44C, obtained via native CoreText then centred/y-flipped into the existing24-unit shared Glyph registry. It was not hand-drawn; no dependency/font installed. Font SHA-256: `67c44fe9183b002e79dde7f6977e2988661c9a3e4a3c5fce968787efdbed823c`. Source/full MIT attribution in `NOTICE` and `website/public/licenses/cupertino-icons.txt`. Existing SVG even-odd fill rules retained; actual vector bounds are nonzero and inside24 units.

## Verification

- **28 focused Flutter tests passed**, zero failures/skips: `/tmp/10-01-info-green.log`. Tests cover actual library icon, f13 size, exact f8/f21 gaps, decorative semantics, equal fitting-width Data/Loading/Error geometry, neutral inline Retry, narrow/200%/Red Mode, spinner, empty m2 track, real second repository fetch/recovery and A→B/late-response guards.
- Focused analysis: **4 existing info findings; zero introduced findings/errors**, `/tmp/10-01-info-analysis.log`, compared with `/tmp/10-01-baseline-analysis.log` under the same lint configuration.
- All six ordered website checks passed: `/tmp/10-01-info-{tsc,lint,webpack,turbo,check,http}.log`. HTTP registered pages all200, Chrome console/server clean. Root static check `/tmp/10-01-info-root-check.log` passes including tracked-font rule. 47 source copies match; canonical/app widgets identical; `git diff --check` passes.
- Icon RED actual widget failure was classified RED_EVIDENCE_OK: `10-01-info-red-evidence.json`. The ignored TAP adapter executes the real Flutter target, not synthetic output.
- `/tmp/10-01-info-visual.json`: icon13×13, icon→message8, pair→Retry21; Data=Loading=Error75.203125 high, same without Retry. Natural Retry31×23, transparent web pointer target55×55, pointer/keyboard recovery pass, m2 track empty, reduced spinner still, zero JS errors. The source vector has actual bounds about20.48×20.53 inside the24-unit viewbox.

## Review

**http://127.0.0.1:3119/components/cloud-bar** serves this latest scratch production build. Owner server/output untouched; own review server retained.

Reviewed screenshots: `/tmp/10-01-info-loading-final.png`, `/tmp/10-01-info-desktop-error.png`, `/tmp/10-01-info-narrow-error.png`, `/tmp/10-01-info-text200-error.png`, `/tmp/10-01-info-reduced-loading.png`, `/tmp/10-01-info-focus.png`. Captured after fonts.ready and settled animation frames; desktop1440/narrow390 and text-only200%. Root separately reviewed desktop/narrow error with the visible icon pair/action separation.

Live simulator first-frame, live Red Mode visual and owner mobile acceptance remain open (WINDOWS1/2). Automated tests do not establish device visual, full-suite, scientific, signing or release qualification. Account-specific facts remain unknown. All earlier scoped commits and APIs remain documented in historical checkpoints; no `.planning`/root `CLAUDE.md` staged, app/site commits separate, unrelated owner edits preserved.

Tracer presentation human-check was approved by the owner's explicit **“perfect, go ahead”** response. A continuation reconciled commits, current mirrors and recorded evidence and wrote `10-01-SUMMARY.md`. Orchestrator may now run wave gates and continue dependency order; completed production work must not be re-executed. Metadata commit intentionally skipped with `commit_docs=false`. Device/live Red Mode evidence remains open as recorded above.
