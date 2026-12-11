# Phase 14: Rebuilt and validated zone release - Discussion Log

> **Audit trail only.** Do not use as input to planning, research, or execution agents.
> Decisions are captured in CONTEXT.md — this log preserves the alternatives considered.

**Date:** 2026-12-09
**Phase:** 14-Rebuilt and validated zone release
**Areas discussed:** Ground truth and adoption bar, 25 cities and the 3 failures, Release identity and API, Activation and rollback

---

## Ground truth and adoption bar

| Option | Description | Selected |
|--------|-------------|----------|
| Globe at Night + other open SQM | Core CC BY 4.0 data plus other licence-checked networks | ✓ |
| Globe at Night only | One licence, thinner coverage | |
| You decide | After station counts | |

**User's choice:** Globe at Night + other open SQM.

| Option | Description | Selected |
|--------|-------------|----------|
| Absolute targets + beat legacy | |bias| ≤ 0.10, RMSE ≤ 0.30 and better than legacy by a margin | ✓ |
| Beat legacy only | | |
| Absolute targets only | | |

**User's choice:** Absolute targets + beat legacy.

| Option | Description | Selected |
|--------|-------------|----------|
| Legacy chain + ladder, fully released | Fallback if calibration fails | ✓ |
| Block the phase | | |

**User's choice:** Legacy chain + ladder, fully released.

| Option | Description | Selected |
|--------|-------------|----------|
| Dataset stays aerosol-neutral | Reference atmosphere, live AOD only in verdict | initially ✓ |
| Correct stations for their aerosol | CAMS AOD per reading | |
| Researcher decides from literature | Lock no-double-count and recording only | ✓ (final) |

**User's choice:** Initially aerosol-neutral; the user then asked "Should it?" and the choice was changed to researcher decides from literature.
**Notes:** Aerosol-neutral had been a choice to avoid double counting, not an established fact; measured SQM includes the night's haze. Later the owner stated that aerosol is not fixed, so it must never decide a fixed property like a zone; D-05 was tightened to that (researcher only chooses how to handle haze in the calibration readings).

| Option | Description | Selected |
|--------|-------------|----------|
| Re-derive from published sources | Verify Falchi legend and SQM/Bortle correspondences; cite or label every edge | ✓ |
| Keep ladder, add citations | | |

**User's choice:** Re-derive from published sources.
**Notes:** User: "i want the new scale to be research backed, not something AI whipped up". The v2.0 ladder was partly justified by matching legacy thresholds (circular) and has an unverified Falchi claim.

---

## 25 cities and the 3 failures

| Option | Description | Selected |
|--------|-------------|----------|
| Re-derive expected from measurement | Atlas only as labelled comparison | ✓ |
| Keep atlas-derived as the check | | |

**User's choice:** Re-derive expected from measurement.

| Option | Description | Selected |
|--------|-------------|----------|
| Investigate, then fix or document | | ✓ |
| Must pass or be fixed | | |
| Document only | | |

**User's choice:** Investigate, then fix or document.
**Notes:** User challenged the "inherent VIIRS limit" wording: they recalled a latitude/longitude problem rather than a zone problem, and Singapore as a very bright place. Records confirm the Phase 2 causes were "likely" and never measured; investigation order set to coordinates/H3 first.

---

## Release identity and API

| Option | Description | Selected |
|--------|-------------|----------|
| Release id on every response + manifest | | ✓ |
| Versioned URL paths | | |

**User's choice:** Release id on every response + manifest.

| Option | Description | Selected |
|--------|-------------|----------|
| Rename with the new schema version | `radiance` and `r`; legacy shape kept for installed apps | ✓ |
| Keep legacy names this phase | | |

**User's choice:** Rename with the new schema version.

| Option | Description | Selected |
|--------|-------------|----------|
| Keyed by release; keep old until new is confirmed | | ✓ |
| Flush on release change | | |

**User's choice:** Keyed by release.

---

## Activation and rollback

| Option | Description | Selected |
|--------|-------------|----------|
| Load beside, then flip a pointer | | ✓ |
| Replace in place | | |

**User's choice:** Load beside, then flip a pointer.

| Option | Description | Selected |
|--------|-------------|----------|
| Server pointer flip back | | ✓ |
| App keeps usable release | | ✓ |
| Saved metadata untouched | | ✓ |
| Cost stays inside free tier | | ✓ |

**User's choice:** All four.

---

## Claude's Discretion

- Release id naming and manifest layout; extra SQM networks after licence checks; the fixed margin over legacy; failure-tag vocabulary.

## Deferred Ideas

- Retiring the legacy `/zone/` response shape; separate offline `zones.db` release identity if it needs its own work.
