---
phase: 18-extensive-catalogue-discovery-and-observing-details
fixed_at: 2026-12-26T10:56:43Z
review_path: .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-REVIEW.md
iteration: 1
findings_in_scope: 4
fixed: 4
skipped: 0
status: all_fixed
---

# Phase 18 code review fixes

This pass addresses the four findings in the incremental review of `43cdb880..dff161b9`. Automated regressions passed for each finding. Human verification on a physical device and against live providers remains pending.

## Fixed Issues

### CR-01: Rise and set can describe the previous version of the object

**Commit** `9560f75c`

Rise, set and transit use the object ID, name and coordinates in their input key. The detail screen, shared consumers and Retry use the same key. A widget regression reloads a fixed direction under the same ID, checks Loading and verifies that Retry calculates and displays the times for the corrected coordinates.

### WR-01: A full SATCAT name record loses a valid cooldown on cancellation

**Commit** `a836a87a`

A full record defers a new name until an active deadline expires. The retained deadlines survive cancellation and restart. The regression fills all 64 slots, tests a deferred admission and cancellation in an expired slot, and confirms the oldest active deadline survives.

### WR-02: A missing HTTP status can erase the count for a SATCAT request that reached the service

**Commit** `2c0b77fa`

An exception during a discovery send is an interruption even when no response headers arrived. SATCAT preserves that request's cadence and applies transport backoff. The transport and durable-policy tests distinguish interruption from confirmed offline failure and check the cadence after restart.

### WR-03: A body failure can shorten a provider's stated wait

**Commit** `153e0356`

The registry preserves a wait or stop once it records a failure status. An interruption after an ordinary answer status still starts normal transport backoff. The regression uses an HTTP 300 body failure with Sesame and JPL to exercise both paths and checks Sesame's stated and default waits.

The website documentation and six source mirrors were updated in the separate commit `f3e55160`. The SATCAT capacity comment was corrected in `7c4add5a` and its mirror was synced in `f094bf90`.

## Verification

- All checks ran in the main checkout because the project's GSD configuration disables worktrees.
- Flutter observing and UI tests passed with 199 passing and nine opt-in skips. Provider and catalogue tests passed with 356 passing.
- The screenshot fixture passed at 390 and 320 logical pixels, including Red Mode at 320. Reviewed all three settled rise and set fixtures under `/tmp/astr-phase18-fix-captures/`.
- Reviewed the updated SATCAT documentation in production browser captures at 1200 and 520 pixels. The PNGs are in the same capture directory.
- Flutter analysis of the changed Dart files passed with 158 informational diagnostics and no warnings or errors. Full-repository Flutter analysis reported 4,188 errors in the website source mirrors and archived code, 94 warnings and 1,659 informational diagnostics.
- Python catalogue contract and corruption checks passed. Dart passed all 27 shared catalogue vectors.
- Website TypeScript, ESLint, webpack build, Turbopack build and static checks passed. All 150 source copies matched the repository. The production HTTP check returned 200 with the expected content for every page and the icon. Headless Chrome console and server log checks passed. Static checks and source sync were rerun after the comment-only mirror update.
- Live providers and physical devices were not exercised.
