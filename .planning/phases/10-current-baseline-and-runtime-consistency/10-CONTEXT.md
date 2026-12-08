# Phase 10: Current baseline and runtime consistency - Context

**Gathered:** 2026-10-31
**Status:** Ready for planning

<domain>
## Phase Boundary

Finish documentation reconciliation and remaining shared-observer/data-state integration from the actual current baseline. Owns DOC-01, DOC-02, DOC-03, RUN-01 and RUN-02. Preserve the completed 14-plan UI migration, active JPL backend and existing observer/envelope work. Reconcile pre-existing website edits without overwriting them or restoring legacy UI.

The owner explicitly added feedback-component refinement and replacement of loading/startup Lotties during this discussion: shared toast/dialog treatment, GPS-off recovery prompts, ordinary blue loading spinner, and minimal branded startup with real initialization status. Include these in Phase 10 planning as bounded changes to existing components/startup. Do not infer a full redesign or reorder later phases.

This command captures decisions only; it does not implement features, deploy, publish data or submit to stores. Inventory developer-account access and testing prerequisites early as required by the roadmap; do not request secrets or infer account status.
</domain>

<decisions>
## Implementation Decisions

### Returning to Astr and location recovery
- **D-01:** A genuine return after five minutes away resets shared manual place/date to current location and time. Shorter app switches preserve the manual selection. Permission prompts, in-app pickers and brief system interruptions remain exempt; do not classify every resumed event as a reset.
- **D-02:** If current location cannot be resolved, retain previous content only with its actual place/date clearly identified, while offering manual search and an explicitly labelled last-known location. Do not show that content as results for a newly resolved/current location. Preserve the agreed ten-second acquisition budget excluding OS permission-prompt time, immediate fallback on denial and generation-safe late-response handling.
- **D-03:** Distinguish location services switched off, permission denial and acquisition timeout. GPS-off guidance must accurately tell the user to turn on location services in settings; do not prescribe that fix for every acquisition failure. Manual location selection stays available.
- **D-04:** Use the shared larger dialog for GPS-off recovery, with **Ignore** and **Understood** actions. Review/refine the existing shared toast and dialog under the complete design-system rules, including working React/Flutter examples and documented interaction/accessibility states.
- **D-05:** **Understood** dismisses the dialog and permits another reminder after ten minutes while Astr is open, if GPS remains off. No background notifications or background reminder service. If a reminder becomes due while backgrounded, show one on return if still applicable; never stack missed reminders. Recheck whether the condition still exists before prompting.
- **D-06:** **Ignore** suppresses GPS-off reminders across app restarts until the user explicitly tries current location again. Ordinary automatic resume/acquisition must not silently cancel this choice.

### Changing place/date and loading
- **D-07:** Update the shared selected place/date immediately. Replace affected old values with loading placeholders immediately, so old results cannot appear to belong to the new selection. Retain content independent of the changed inputs.
- **D-08:** Reveal independently valid results progressively as they become ready; astronomy need not wait for weather. A result requiring missing inputs cannot be presented as complete or confidently inferred.
- **D-09:** Use subtle skeletons or low-opacity pulses in affected value regions, visibly signalling a pending new value. Supply a static loading equivalent under reduced motion and accessible loading semantics. Keep their treatment inside shared documented components.
- **D-10:** Routine refreshes for the same selection happen quietly in the background while existing values remain usable. Do not add routine **stale** badges, refresh notices or **Updating** labels. This final owner clarification supersedes the earlier recommendation to show freshness/Updating during every refresh. Preserve provenance internally; disclose age/context when it materially affects interpretation, particularly explicitly retained previous-location content. Quiet refresh never authorizes showing invalid data or another selection's values.
- **D-11:** Replace the current in-app loading Lottie with a simple normal blue spinner using the design system's existing palette/tokens. Reconcile the existing spinner component's current text-colour-only contract and examples with this owner-selected treatment; do not introduce an arbitrary hard-coded blue.

### Startup presentation and actual readiness
- **D-12:** Remove the startup Lottie. Use a simple design-system deep-space gradient backdrop, the Astr logo centred with **Astr** in the heading font (Satoshi), and a restrained fade. Logo and name fade in together, remain while initialization requires it, then transition into the usable app. No forced loop count or artificial display delay.
- **D-13:** Startup uses a simple rotating **star icon spinner**, with separate status text. This is the startup-specific loader; ordinary in-app loading uses the blue spinner. Honour reduced motion. A more elaborate custom branded icon animation is not required.
- **D-14:** Remove misleading startup copy such as **Connecting to NASA**. Show short truthful messages tied to work actually running, such as **Loading sky data** and **Finding your location** only during those steps. No decorative fake progress or provider connections that are not happening. Trace actual initialization/router work rather than treating an immediately set boolean or animation completion as proof of readiness.
- **D-15:** Optional weather/service failure must not trap users on startup or require acknowledgment of every failed service. Open usable parts of the app and explain limitations in affected sections. Reserve blocking startup feedback for failures that truly prevent initialization from continuing. Location acquisition remains bounded and offers the agreed fallback.

### Partial, missing and unavailable results
- **D-16:** Show available facts normally. Explain missing inputs briefly beside the affected guidance, without an overall partial-data banner or technical maintenance labels.
- **D-17:** When weather is too old or unavailable for reliable guidance, keep independent facts visible, withhold the affected verdict and show an inline explanation such as **Weather unavailable for this time**, with **Retry** when recovery is possible. Never manufacture clear sky, Zone 1, a moonless night or a confirmed catalogue miss.
- **D-18:** Recover automatically when appropriate under existing deduplication/backoff/eligibility contracts; also offer Retry. Reveal recovered results quietly, without a success popup or toast. Retry availability must reflect recoverability; unsupported coverage is not a transient outage.
- **D-19:** Unsupported weather coverage does not change the user's selected place/date or hide supported astronomy. Explain unavailable weather locally as **Weather unavailable for this place/time** and withhold guidance that depends on it.
- **D-20:** Retain the common envelope's distinctions and provenance at repository boundaries even where presentation abstracts them. Corrupt, missing, offline, stale, partial and confirmed-absence outcomes must not collapse into fabricated defaults. Scientific validity and usable cached payloads remain separate from routine refresh messaging.

### Carried-forward delivery rules
- **D-21:** Each step names and updates affected specs/component/API pages, working React/TypeScript and Flutter examples, app code, source mirrors and evidence together. Website page → shared Flutter source → byte-identical app mirror → screen remains binding. No deferred documentation cleanup and no replay of completed UI/JPL foundations.
- **D-22:** Preserve existing working-tree changes. Keep app and website commits separate; never stage root CLAUDE.md or .planning; commit_docs is false. Record actual tests, analysis, builds, website checks and visual evidence; unrun checks remain unrun. Historical checkpoint totals are not fresh results.
- **D-23:** During verify-work, apply in-scope design improvements directly with matching documentation/code and necessary change-specific checks in that session. No separate design fix-planning or re-verification loop. Physical-device release qualification remains Phase 20.

### Agent's Discretion
- Exact component composition, token choices within the existing blue/deep-space palette, fade/pulse timing, accessible labels and final concise copy follow the binding design rules and selected behavior. No new design system or arbitrary colours/scales.
- Choose implementation, state representation, controlled-clock tests and plan decomposition after inspecting current code. These technical choices were not delegated back to the owner.
- A settings deep-link or a third dialog action was not selected; the agreed actions are Ignore and Understood with accurate settings guidance. Do not silently replace these with a different action scheme.
</decisions>

<canonical_refs>
## Canonical References

**Downstream agents must read these before planning or implementing; current owner decisions above take precedence over historical status or superseded workflow exceptions.**

### Current scope and contracts
- `docs/next-steps.md` — section 11 ordering; R integration and accepted observer/fallback behavior.
- `docs/runtime-contracts.md` — shared selection, generations, envelopes, cache ownership, failure semantics and acceptance scenarios. Reconcile historical implementation-status statements against current code.
- `website/AGENTS.md` — binding design rules, component pipeline, source mirrors and required website verification.
- `docs/session-handoff.md` — historical checkpoints and remaining integration; distinguish from newer completed migration evidence.
- `.planning/PROJECT.md` — current baseline, constraints and explicit owner decisions.
- `.planning/REQUIREMENTS.md` — DOC-01–03, RUN-01–02 and cross-phase acceptance rules.
- `.planning/ROADMAP.md` — Phase 10 boundary and mandatory documentation/React/design gates; record these explicit discussion additions in planning without reordering phases.

### Feedback/loading and startup
- `website/content/components/dialog.mdx` — existing dialog API, design tokens and source-backed examples.
- `website/content/components/toast.mdx` — existing toast presentation and lifecycle.
- `website/content/components/spinner.mdx` — existing spinner/reduced-motion contract; blue treatment requires aligned updates.
- `website/content/components/status.mdx` — shared feedback/loading presentation to reconcile with quiet routine refresh decisions.
- `website/content/components/sky-state.mdx` — affected summary states and guidance.
- `website/content/flutter/astr_feedback.dart` — canonical shared Flutter toast/dialog components.
- `website/content/flutter/astr_widgets.dart` — canonical existing Flutter spinner and readouts.
- `website/src/components/app/app-feedback.tsx` — actual React toast/dialog implementations.
- `website/src/components/app/app-foundations.tsx` — actual React spinner implementation.
- `website/src/components/app/app-ui.css` — shared component styles/tokens.
- `website/content/source/manifest.json` — synchronized source ownership and excerpts.
- `website/scripts/check-docs.mjs` — documentation/source consistency checks.

### Completed implementation evidence
- `.planning/quick/261012-p4h-full-app-redesign-onto-design-system/SUMMARY.md` — completed 14-plan migration; inspect linked summaries as relevant.
- `.planning/quick/261012-p4h-full-app-redesign-onto-design-system/261012-p4h-CONTEXT.md` — historical migration decisions only; its app-first/docs-later exception is superseded by this milestone's synchronized documentation gate.
- `.planning/WINDOWS.md` — pending device visual acceptance; not closed by this discussion.
</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `lib/core/data/data_envelope.dart`: availability, failure reasons, payload and provenance already exist. Integrate rather than inventing a second state vocabulary.
- `lib/core/providers/observer_selection_provider.dart`: combines shared AstrContext, observing night and envelope-backed elevation; deliberately withholds elevation while reloading.
- `website/content/flutter/astr_feedback.dart`: AstrToast/showAstrToast and AstrDialog/showAstrDialog exist; refine and reuse instead of adding screen-local UI. Dialog helper currently returns boolean; keep Ignore/reminder policy explicit in the owning flow.
- `website/content/flutter/astr_widgets.dart`: existing shared spinner, with React counterpart and documented reduced-motion handling.

### Established Patterns
- Flutter/Riverpod feature/domain/repository boundaries, shared observer input and generation-safe asynchronous work.
- Website-owned Flutter design sources mirror byte-for-byte into `lib/core/design/`; live React implementations, source-backed tabs and documentation are required alongside changes.
- Existing `.planning/codebase` maps date to June 2026 and still describe Swiss/legacy behavior; they are historical pointers, not current authority.

### Integration Points
- `lib/features/context/presentation/providers/astr_context_provider.dart`: shared selection/current-time lifecycle; inspect suppression of system-prompt and picker transitions.
- `lib/core/services/device_location_service.dart`: already checks service-enabled and permission states; preserve distinct failure causes through callers.
- `lib/features/splash/presentation/splash_screen.dart`: currently plays `assets/lottie/logo.json` three times before a completion callback; remove the fixed-loop gate in favor of actual readiness.
- `lib/features/splash/presentation/providers/initialization_provider.dart`: starts ephemeris/smart launch in the background and marks initialized immediately. Inspect actual router/startup dependencies before wiring truthful status and readiness.
- `lib/features/splash/domain/services/smart_launch_controller.dart`: location acquisition and zone prefetch distinguish some launch outcomes; align fallback/dialog behavior without calling a zone outage a GPS failure.
- `lib/features/forecast/presentation/providers/forecast_provider.dart`: still adapts legacy forecast repository and throws for unavailable/stale zone. Phase 10 owns truthful adapter/data-state handling; full shared nightly-state replacement remains Phase 19.
- Home/weather/zone and object adapters need current-input loading boundaries and local availability presentation. Complete astronomy event/height contracts remain Phase 11; catalogue expansion remains later phases.
</code_context>

<specifics>
## Specific Ideas

- Minimal startup: deep-space gradient, centred logo and **Astr** in Satoshi, simple fade, rotating star and separate real-work messages.
- The owner rejected the existing loading/startup Lotties and misleading **Connecting to NASA** copy.
- User's intent: make stargazing information approachable. Hide ordinary maintenance; show loading where old values could mislead after a selection change, and explain failures only where they affect guidance.
- Subtle skeleton/pulse instead of old cloud-cover or other numbers during changed-input loading; simple blue spinner where a spinner is appropriate.
- GPS-off dialog uses **Ignore** versus **Understood**, with a ten-minute foreground reminder and durable opt-out until explicit current-location retry.
</specifics>

<deferred>
## Deferred Ideas

- Accelerometer/other future sensor-setting prompts; no sensor feature added in this phase.
- More elaborate custom icon-based branded loader; the simple startup star spinner is in scope now.
- Existing roadmap deferrals stand: astronomy completion in Phase 11, catalogue/source/cache work in its owning phases, full Forecast nightly-model acceptance in Phase 19, physical-device release qualification in Phase 20, privacy/signing/submission in Phase 21. Twilight, map/AR, equipment and a full React PWA remain deferred.
</deferred>

---

*Phase: 10-current-baseline-and-runtime-consistency*
*Context gathered: 2026-10-31*
