# Phase 19: Forecast and migrated-screen acceptance - Discussion Log

> **Audit trail only.** Do not use as input to planning, research, or execution agents.
> Decisions are captured in CONTEXT.md — this log preserves the alternatives considered.

**Date:** 2026-12-28
**Phase:** 19-forecast-and-migrated-screen-acceptance
**Areas discussed:** Event source, Forecast day rows, Legacy removal gate, Acceptance sweep

---

## Event source

| Option | Description | Selected |
|--------|-------------|----------|
| Own calculations | Compute on device with Swiss Ephemeris | ✓ |
| Bundled catalogue file | Precomputed dated JSON in assets or R2 | |
| Hybrid | Compute geometry events, ship table for eclipses/showers | |

**User's choice:** Own calculations. First types: moon phases and conjunctions, meteor showers, eclipses, oppositions/elongations/equinox/solstice (all four).
**Notes:** Meteor showers are not derivable from ephemeris alone; recorded as a documented fixed-table input (D-03) for the researcher.

---

## Forecast day rows

| Option | Description | Selected |
|--------|-------------|----------|
| State + cause, weather-limited days | Astronomical state beyond coverage, weather `--:--` + pill | ✓ |
| Only days with weather coverage | Rows stop where weather ends | |

**User's choice:** State + cause with weather-limited days; tapping a day updates the shared selected night (only days with coverage selectable).

---

## Legacy removal gate

| Option | Description | Selected |
|--------|-------------|----------|
| Delete per caller migration | Delete in the plan that migrates the last caller | ✓ |
| One cleanup plan at the end | Single final deletion plan | |

**User's choice:** Delete per caller migration.

---

## Acceptance sweep

| Option | Description | Selected |
|--------|-------------|----------|
| State matrix + screenshots | Tests, token guard, simulator screenshots at two widths under Red Mode | ✓ |
| Tests only | Screenshots deferred to Phase 20 | |

**User's choice:** State matrix + screenshots.

---

## Claude's Discretion

Event provider internals and caching, meteor-shower table source (subject to provenance), plan ordering.

## Deferred Ideas

None.
