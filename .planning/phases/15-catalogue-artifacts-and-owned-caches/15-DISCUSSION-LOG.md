# Phase 15: Catalogue artifacts and owned caches - Discussion Log

> **Audit trail only.** Do not use as input to planning, research, or execution agents.
> Decisions are captured in CONTEXT.md — this log preserves the alternatives considered.

**Date:** 2026-12-18
**Phase:** 15-catalogue-artifacts-and-owned-caches
**Areas discussed:** Build scope vs cleared sources, Build pipeline (state and tooling), On-device install/upgrade safety, Recents store/races/byte caps

---

## Build scope vs cleared sources

| Option | Description | Selected |
|--------|-------------|----------|
| Cleared sources only (Recommended) | Real OpenNGC + stars; uncleared families adapter interface only | |
| Cleared + local-only dry runs | Also run uncleared sources locally to prove scale, never publish | ✓ |
| Synthetic only | Fixtures only; real sources in Phase 20 | |

**User's choice:** Cleared + local-only dry runs
**Notes:** Guard question followed.

| Option | Description | Selected |
|--------|-------------|----------|
| Gitignored dir + publish refuses (Recommended) | Ignored scratch path, stamped manifests, publish hard-fails on uncleared | ✓ |
| Metrics only, discard artifacts | Emit counts only | |
| You decide | Planner picks | |

**User's choice:** Gitignored dir + publish refuses

## Build pipeline: state and tooling

| Option | Description | Selected |
|--------|-------------|----------|
| Per-stage checkpoints, hash-keyed (Recommended) | Skip stages with unchanged inputs; reconcile at end | ✓ |
| Per-partition checkpoints | Finer units | |
| Whole-build restart, deterministic | No checkpoints | |

**User's choice:** Per-stage checkpoints, hash-keyed

| Option | Description | Selected |
|--------|-------------|----------|
| Python in scripts/ (Recommended) | Matches existing scripts | ✓ |
| Dart CLI sharing app code | One language | |
| Python build, Dart verifier | Independent read-back gate | |

**User's choice:** Python in scripts/

| Option | Description | Selected |
|--------|-------------|----------|
| Scripted test against local fake bucket (Recommended) | Automated, no R2 cost | ✓ |
| Scripted test + one real R2 rehearsal | Adds owner-run rehearsal | |
| Documented drill only | Runbook | |

**User's choice:** Scripted test against local fake bucket

## On-device install/upgrade safety

| Option | Description | Selected |
|--------|-------------|----------|
| All five + kill-at-every-step (Recommended) | Exhaustive kill-point sweep | ✓ |
| The five listed only | Spec table only | |

**User's choice:** All five + kill-at-every-step

| Option | Description | Selected |
|--------|-------------|----------|
| App-support files + small pointer (Recommended) | Versioned dirs, atomic rename, pointer file | ✓ |
| SQLite per release | Read-only db per release | |
| You decide | Planner picks | |

**User's choice:** App-support files + small pointer

| Option | Description | Selected |
|--------|-------------|----------|
| Until new release verified and used once (Recommended) | Delete previous after verified open | ✓ |
| Always keep one previous | Permanent 2x core | |
| Delete on activate | Smallest footprint | |

**User's choice:** Until new release verified and used once

## Recents store, races and byte caps

| Option | Description | Selected |
|--------|-------------|----------|
| One Hive box, single-record ledger (Recommended) | Matches weather/air-quality | ✓ |
| SQLite table | Transactional | |
| You decide | Planner picks | |

**User's choice:** One Hive box, single-record ledger

| Option | Description | Selected |
|--------|-------------|----------|
| Provisional caps, labelled proposals (Recommended) | Enforced now, locked after device runs | ✓ |
| Configurable, no defaults enforced | Numbers later | |

**User's choice:** Provisional caps, labelled proposals

**Notes:** The late-write question (ownership generation vs cancel tokens) was not asked: already specified in `docs/runtime-contracts.md`, recorded as D-10.

## Claude's Discretion

Checkpoint format and stage names, manifest field names beyond spec s8, provisional cap values, app-support directory layout, fake-bucket implementation.

## Deferred Ideas

Real R2 rehearsal (Phase 20), per-partition checkpoints, locking budgets from device measurements.
