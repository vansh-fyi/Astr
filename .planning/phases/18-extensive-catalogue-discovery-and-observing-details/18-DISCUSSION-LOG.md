# Phase 18: Extensive catalogue discovery and observing details - Discussion Log

> **Audit trail only.** Do not use as input to planning, research, or execution agents.
> Decisions are captured in CONTEXT.md — this log preserves the alternatives considered.

**Date:** 2026-12-25
**Phase:** 18-extensive-catalogue-discovery-and-observing-details
**Areas discussed:** Search screen and results, Live providers and family routing, Typo/prefix and index portions, Detail page and naked-eye guidance

**Owner request:** Also read the Sky Map changes made outside the milestone scope (satellite tracking) and use them. Reviewed commits 280fca9, c9d14d4, a49eeda.

---

## Search screen and results

| Option | Description | Selected |
|--------|-------------|----------|
| Objects search field | Full catalogue search in Objects; Sky Map keeps its index and hands text over | ✓ |
| Shared search component in both | One component backed by the catalogue repository | |
| Objects only, map unchanged | No hand-over | |

| Option | Description | Selected |
|--------|-------------|----------|
| Grouped by family | Local first, per-group provider status | ✓ |
| One ranked list with source chips | Single list | |
| Local list, then "Search online" step | Online only on tap | |

| Option | Description | Selected |
|--------|-------------|----------|
| One scope line plus per-group pills | Plain scope line, (i) pill on problems | ✓ |
| Only on problems | Banner only when partial or failed | |

| Option | Description | Selected |
|--------|-------------|----------|
| Local live, online on pause or submit | About 600 ms pause | ✓ |
| Online on submit only | | |

| Option | Description | Selected |
|--------|-------------|----------|
| Recents then Popular | Empty query state | ✓ |
| Category list as today | | |

**User's choice:** Recommended option on every question.

---

## Live providers and family routing

| Option | Description | Selected |
|--------|-------------|----------|
| Local candidates, then per-family "Search online" rows | Names ask for a family | ✓ |
| Automatic family detection | Infer from grammar | |
| Designations auto, names ask | Spec routing table as written | |

| Option | Description | Selected |
|--------|-------------|----------|
| Reuse Sky Map active feed when present, else SATCAT | | ✓ |
| SATCAT only, separate from the map | | |
| Objects opt-in loads the active feed | | |

| Option | Description | Selected |
|--------|-------------|----------|
| All four adapters, gated by owner clearance | | ✓ |
| Vertical slice: JPL and CelesTrak only | | |
| Stars and deep sky first | | |

| Option | Description | Selected |
|--------|-------------|----------|
| Identity only, position --:-- with the reason | Map waiver stays map-only | ✓ |
| Extend the map's ±1 day limit to Objects | | |

**User's choice:** Recommended options. The first question's options overlapped; designation grammar still routes automatically per the locked spec routing table, recorded as D-06.

---

## Typo, prefix and index portions

| Option | Description | Selected |
|--------|-------------|----------|
| Only after exact fails, as "Did you mean" rows | | ✓ |
| Always show suggestions alongside exact | | |

| Option | Description | Selected |
|--------|-------------|----------|
| Cleared sources only, fetched by prefix on demand | | ✓ |
| Bundle more into the core instead | | |

**User's choice:** Recommended options.

---

## Detail page and naked-eye guidance

| Option | Description | Selected |
|--------|-------------|----------|
| Identity, then position, then events, then guidance | | ✓ |
| Verdict card first once everything is ready | | |

| Option | Description | Selected |
|--------|-------------|----------|
| Verdict with reason, from magnitude, sky and altitude | | ✓ |
| Position and timing only, no verdict | | |

**User's choice:** Recommended options.

---

## Coverage tracking

| Option | Description | Selected |
|--------|-------------|----------|
| Per-family coverage table with named open gates | | ✓ |
| Close the phase on the slice, gaps as backlog | | |

**User's choice:** Recommended option. The owner asked for a plain-English summary with examples before writing context, then confirmed.

## Claude's Discretion

Debounce value, result limits, ranking, group order, copy; shard scheme, byte caps and cache keys; Sky Map hand-over mechanics and accessibility structure; guidance thresholds.

## Deferred Ideas

Extending provisional satellite limit to Objects; shared Objects/Sky Map search component; non-ISS satellite passes in Objects; device-measured budgets; real R2 rehearsal.
