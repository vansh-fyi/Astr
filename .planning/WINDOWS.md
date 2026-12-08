---
schema_version: 1
open_count: 3
waived_count: 0
fixed_count: 4
total_count: 7
last_updated: 2026-12-04T06:24:10.610Z
---

# Broken Windows Ledger

> Cross-phase defect register. With `workflow.windows_enforce` enabled, `/gsd-ship` blocks while `open_count > 0`.
> Waive with `gsd-tools windows waive <id> "<reason>"` (reason required).
> Mark fixed with `gsd-tools windows fixed <id>`.

| id | phase | kind | file | line | description | status | reason | recorded_at | resolved_at |
|----|-------|------|------|------|-------------|--------|--------|-------------|-------------|
| 1 | quick-261012-p4h | unrun-verify | .planning/quick/261012-p4h-full-app-redesign-onto-design-system/261012-p4h-14-SUMMARY.md |  | Device visual walk-through not run; no connected mobile device or simulator | open |  | 2026-10-13T07:27:14.192Z |  |
| 2 | 10 | unrun-verify | docs/phase-10-reconciliation.md |  | Plan 10-01 live simulator first-frame and live Red Mode visual review not run; owner mobile visual acceptance remains open. | fixed | Phase 10 simulator checklist confirmed by owner | 2026-11-01T05:18:09.758Z | 2026-12-02T06:25:15Z |
| 3 | 20 | unrun-verify | lib/core/services/device_location_service.dart |  | Physical Android and iOS permission prompts, disabled services, timeout and last-known/manual fallback qualification remains open. | open | Phase 10 simulator checklist confirmed by owner | 2026-11-01T11:43:27.877Z |  |
| 4 | 10 | unrun-verify | lib/core/design/astr_feedback.dart |  | 10-03 shared dialog/toast: live simulator/physical-device review (Red Mode overlay, platform back gesture, screen reader announcement and dismiss, OS large text) not run; only widget renders and headless web captures exist | fixed | Phase 10 simulator checklist confirmed by owner | 2026-11-01T13:48:21.247Z | 2026-12-02T06:25:15Z |
| 5 | 10 | unrun-verify | lib/features/context/presentation/providers/observer_lifecycle_provider.dart |  | 10-04 Task 2 human-check not run: simulator/device OS permission prompt, date/location picker, short switch and genuine five-minute return; only controlled-clock and widget tests ran | fixed | Phase 10 simulator checklist confirmed by owner | 2026-11-01T16:32:14.815Z | 2026-12-02T06:25:15Z |
| 6 | 10 | unrun-verify | website/content/components/conditions-graph.mdx |  | 10-09 visual review not captured: desktop/narrow doc screenshots, simulator sheets (loading/error/partial/NoNight), 200% text, Red Mode, reduced motion | fixed | Phase 10 simulator checklist confirmed by owner | 2026-11-02T10:08:11.576Z | 2026-12-02T06:25:15Z |
| 7 | 11 | unrun-verify | lib/features/forecast/presentation/forecast_screen.dart |  | 11-06 human-check not run: app simulator Forecast rows (Moon pill, --%), Red Mode, reduced motion, VoiceOver/TalkBack, keyboard focus and browser 200% text zoom on the Status Forecast cases | open |  | 2026-12-04T06:24:10.610Z |  |

````json
[
  {
    "id": 1,
    "kind": "unrun-verify",
    "phase": "quick-261012-p4h",
    "file": ".planning/quick/261012-p4h-full-app-redesign-onto-design-system/261012-p4h-14-SUMMARY.md",
    "line": null,
    "description": "Device visual walk-through not run; no connected mobile device or simulator",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-10-13T07:27:14.192Z",
    "resolved_at": null,
    "milestone": "v1.0"
  },
  {
    "id": 2,
    "kind": "unrun-verify",
    "phase": "10",
    "file": "docs/phase-10-reconciliation.md",
    "line": null,
    "description": "Plan 10-01 live simulator first-frame and live Red Mode visual review not run; owner mobile visual acceptance remains open.",
    "status": "fixed",
    "reason": "Phase 10 simulator checklist confirmed by owner",
    "recorded_at": "2026-11-01T05:18:09.758Z",
    "resolved_at": "2026-12-02T06:25:15Z",
    "milestone": "v1.1"
  },
  {
    "id": 3,
    "kind": "unrun-verify",
    "phase": "20",
    "file": "lib/core/services/device_location_service.dart",
    "line": null,
    "description": "Physical Android and iOS permission prompts, disabled services, timeout and last-known/manual fallback qualification remains open.",
    "status": "open",
    "reason": "Phase 10 simulator checklist confirmed by owner",
    "recorded_at": "2026-11-01T11:43:27.877Z",
    "resolved_at": null,
    "milestone": "v1.1"
  },
  {
    "id": 4,
    "kind": "unrun-verify",
    "phase": "10",
    "file": "lib/core/design/astr_feedback.dart",
    "line": null,
    "description": "10-03 shared dialog/toast: live simulator/physical-device review (Red Mode overlay, platform back gesture, screen reader announcement and dismiss, OS large text) not run; only widget renders and headless web captures exist",
    "status": "fixed",
    "reason": "Phase 10 simulator checklist confirmed by owner",
    "recorded_at": "2026-11-01T13:48:21.247Z",
    "resolved_at": "2026-12-02T06:25:15Z",
    "milestone": "v1.1"
  },
  {
    "id": 5,
    "kind": "unrun-verify",
    "phase": "10",
    "file": "lib/features/context/presentation/providers/observer_lifecycle_provider.dart",
    "line": null,
    "description": "10-04 Task 2 human-check not run: simulator/device OS permission prompt, date/location picker, short switch and genuine five-minute return; only controlled-clock and widget tests ran",
    "status": "fixed",
    "reason": "Phase 10 simulator checklist confirmed by owner",
    "recorded_at": "2026-11-01T16:32:14.815Z",
    "resolved_at": "2026-12-02T06:25:15Z",
    "milestone": "v1.1"
  },
  {
    "id": 6,
    "kind": "unrun-verify",
    "phase": "10",
    "file": "website/content/components/conditions-graph.mdx",
    "line": null,
    "description": "10-09 visual review not captured: desktop/narrow doc screenshots, simulator sheets (loading/error/partial/NoNight), 200% text, Red Mode, reduced motion",
    "status": "fixed",
    "reason": "Phase 10 simulator checklist confirmed by owner",
    "recorded_at": "2026-11-02T10:08:11.576Z",
    "resolved_at": "2026-12-02T06:25:15Z",
    "milestone": "v1.1"
  },
  {
    "id": 7,
    "kind": "unrun-verify",
    "phase": "11",
    "file": "lib/features/forecast/presentation/forecast_screen.dart",
    "line": null,
    "description": "11-06 human-check not run: app simulator Forecast rows (Moon pill, --%), Red Mode, reduced motion, VoiceOver/TalkBack, keyboard focus and browser 200% text zoom on the Status Forecast cases",
    "status": "open",
    "reason": "",
    "recorded_at": "2026-12-04T06:24:10.610Z",
    "resolved_at": null,
    "milestone": "v1.1"
  }
]
````
