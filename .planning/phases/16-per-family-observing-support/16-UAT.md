---
status: complete
phase: 16-per-family-observing-support
source: [16-VERIFICATION.md]
started: 2026-12-20
updated: 2026-12-20
---

## Current Test

[testing complete; checks 3 and 4 deferred, not run]

## Tests

### 1. Provider orbit data is not published or proxied
expected: No provider payload or live-derived value in the app bundle, website or public fixtures.
result: pass
note: accepted by the owner 2026-12-20

### 2. An unavailable target never shows another object's position
expected: A moon, stale orbit or satellite shows --:-- and its reason.
result: pass
note: accepted by the owner 2026-12-20

### 3. Listed star and M31/M42/M45 on a real device
expected: Rise, set and graph agree for the selected site and date.
result: skipped
reason: deferred by the owner 2026-12-20; not run

### 4. Planets and the sky, and Catalogue lookup pages
expected: Desktop and narrow widths, red mode and keyboard use; unavailable values read --:-- with one reason.
result: skipped
reason: deferred by the owner 2026-12-20; not run

## Summary

total: 4
passed: 2
issues: 0
pending: 0
skipped: 2
blocked: 0

## Gaps
