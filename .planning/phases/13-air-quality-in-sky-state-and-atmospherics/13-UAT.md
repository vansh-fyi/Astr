---
status: complete
phase: 13-air-quality-in-sky-state-and-atmospherics
source: [13-VERIFICATION.md]
started: 2026-12-08T16:58:19Z
updated: 2026-12-08T18:22:50.582Z
---

## Current Test

[testing complete]

## Tests

### 1. VoiceOver and TalkBack over the AIR QUALITY and HAZE readouts (re-test)
expected: AIR QUALITY and HAZE read value, standard and category; the statement pill reads in full; Retry is reachable and announced when offered.
result: pass
note: "First reported as an issue (owner removed the Home badge and two Atmospherics rows, fixed directly); re-tested on the remaining readouts and passed 2026-12-08."

### 2. Red night-vision overlay on a device
expected: Tints collapse under the red overlay; the number, the named standard and the words still carry the meaning.
result: pass

### 3. Large text (200%) and narrow width (about 233 px) on a device
expected: The AQI foot fits without clipping (measured 189.0 against 191.0 free in the widget test); the note pill wraps and grows.
result: pass

### 4. Owner review of the science prose and every proposal constant
expected: Confirm or change 0.05 AOD reference/default, 0.25 mag haze rule, 0.5 tested range, 3 h refresh, 12 h stale, cams_global pin, 5.0 AOD bound / 200-hour cap, tint mapping.
result: pass
note: "Confirmed as proposed (owner, 2026-12-08). Constants remain proposals, not measurements; 0.05 default noted as optimistic vs typical global AOD 0.1-0.2."

### 5. Owner decision on W-1 (out-of-range AOD flag) and W-2 (Retry no-op inside the 3 h gate)
expected: W-1: either add an out-of-range disclosure to the verdict and hero, or delete aerosolInTestedRange and narrow the three docs claims. W-2: Retry must visibly do something, or not be offered inside the gate.
result: pass
note: "Owner chose recommended (a, a). W-1: docs and code comment narrowed, aerosolInTestedRange kept (it is covered by the shared vectors); verdict-level disclosure deferred. W-2: Retry offered for a hole only outside the 3 h fresh window."

### 6. SHIP-02: attribution wording and Open-Meteo commercial-use terms
expected: Copernicus/CAMS attribution wording verified; Open-Meteo free tier is non-commercial only, so a store release needs a licence decision.
result: skipped
reason: "Deferred follow-up: attribution is settled (Settings > Accreditation opens astr.vansh.fyi/accreditation); the Open-Meteo commercial-use terms are unconfirmed and the Copernicus attribution sentence is unverified, both for the SHIP-02 release check."

## Summary

total: 6
passed: 5
issues: 0
pending: 0
skipped: 1
blocked: 0

## Gaps

- gap_id: G-13-1
  truth: "The foot reads one phrase per state; Atmospherics rows read value, standard and source"
  status: resolved
  reason: "Owner removed the AQI badge on Home and the explanation and source rows in Atmospherics (commit fix(13): remove the AQI badge...). Resolved by direct fix, not a gap plan."
  severity: major
  test: 1
  resolved_by: direct-fix
  resolved_at: 2026-12-08
  note: "Open consequence: in-app Open-Meteo/CAMS attribution no longer shown; decide placement before release (SHIP-02)."


## Deferred Follow-Ups

- test: 6
  idea: "Confirm Open-Meteo commercial-use terms and verify the Copernicus attribution sentence before release (SHIP-02)"
  deferred_at: 2026-12-08
