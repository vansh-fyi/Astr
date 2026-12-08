# Phase 12: Catalogue source feasibility and repository contracts - Discussion Log

> **Audit trail only.** Do not use as input to planning, research, or execution agents.
> Decisions are captured in CONTEXT.md — this log preserves the alternatives considered.

**Date:** 2026-12-06
**Phase:** 12-catalogue-source-feasibility-and-repository-contracts
**Areas discussed:** Unresolved-rights policy, Measurement protocol, Stable ID and migration, Repository contract shape

---

## Unresolved-rights policy

| Option | Description | Selected |
|--------|-------------|----------|
| Live-only fallback (Recommended) | Family stays discoverable via live lookup/alias path; nothing published from the source; scope not reduced | ✓ |
| Block the family | Not listed as covered until cleared | |
| Treat public-domain/open as cleared | Accept published terms without a reply | |

**User's choice:** Live-only fallback

| Option | Description | Selected |
|--------|-------------|----------|
| Owner sends, Phase 12 proceeds (Recommended) | Owner sends drafts; phase closes with requests recorded and gates open | ✓ |
| Phase 12 waits for replies | Reply or timeout per provider needed | |
| Skip requests, rely on published terms | Send nothing | |

**User's choice:** Owner sends, Phase 12 proceeds

---

## Measurement protocol

| Option | Description | Selected |
|--------|-------------|----------|
| Owner's real devices (Recommended) | One iOS, one Android plus a low-end reference class | ✓ |
| Emulators plus one low-end target | Automation, weaker I/O realism | |
| Defer phone numbers to Phase 20 | Desk estimates now | |

**User's choice:** Owner's real devices

| Option | Description | Selected |
|--------|-------------|----------|
| Design-bound ceilings (Recommended) | Fixed bytes, worst-case read model, kill switch backstop | ✓ |
| Third-party free CDN/static host | Hard free-tier cutoffs, new provider | |
| Alerts plus manual kill switch only | Spec already says not a cap | |

**User's choice:** Design-bound ceilings

| Option | Description | Selected |
|--------|-------------|----------|
| Measure first, then lock (Recommended) | Build real core, measure, lock with headroom | ✓ |
| Keep 50 MB core as a fixed target | Fit data to it | |
| You decide | Claude proposes thresholds | |

**User's choice:** Measure first, then lock

---

## Stable ID and migration

| Option | Description | Selected |
|--------|-------------|----------|
| Opaque random ID (Recommended) | Minted once, redirects for merges | ✓ |
| Deterministic from source key | Hash of namespace + upstream ID | |
| Readable slug for core, opaque for rest | Keep `sun`/`moon` style for bundled bodies | |

**User's choice:** Opaque random ID

**Legacy references to preserve (multi-select):** Hard-coded seed IDs, Separate SQLite DSO/star IDs, Persisted user metadata, Deep-link/route paths (all four)

---

## Repository contract shape

| Option | Description | Selected |
|--------|-------------|----------|
| Distinct result type (Recommended) | Sealed resolved/ambiguous/notFound/unavailable | ✓ |
| List with flags | Candidate list with ambiguous flag | |
| Extend DataEnvelope/Availability | Add ambiguous state | |

**User's choice:** Distinct result type

| Option | Description | Selected |
|--------|-------------|----------|
| Typed capability set per object (Recommended) | Capabilities with validity limits and absence reasons | ✓ |
| Per-family interface | Separate provider interfaces per family | |

**User's choice:** Typed capability set per object

| Option | Description | Selected |
|--------|-------------|----------|
| Contracts and migration only (Recommended) | Real entities/interfaces/resolver/redirects; probes labelled prototypes | ✓ |
| Also wire a working local index | Overlaps Phases 15-18 | |

**User's choice:** Contracts and migration only

---

## Follow-up discussion: Recents and evicted objects

- Owner asked whether live-lookup results can be cached under the Recents rule; confirmed yes, with retention separate from validity, separate search-response budgets, provider caching terms still open (Quaero), and only opened objects available offline.
- Identity record that survives eviction (Astr ID, name, aliases, family): **added** as D-15; planner defines fields and bound.
- Recents cap: **raised from 20 to 40** by the owner (D-16). Spec/REQUIREMENTS/ROADMAP/runtime-contracts text still says 20 and is listed in canonical refs for update.
- Rights policy: owner asked why uncleared sources can't be used; Claude compared Asteria and Stellarium Web credits (both host only open-licensed subsets and fetch the rest live). Owner then chose **option 3**: host only sources with a stated open licence, keep everything else live-only (D-01, D-02, D-02a updated). Live-only explained as: the device asks the provider's own service and keeps a per-device cache; Astr holds no copy.

---

## Claude's Discretion

- ID minting mechanism, sealed-type/interface naming, fixture selection from cleared OpenNGC, low-end reference device class, matrix table structure.

## Deferred Ideas

- Local alias index/search UI (Phases 15-18), packs and Recents lifecycle (Phase 15), family position models (Phase 16), object-detail loading (Phase 18), interactive star map (post-launch), optional ESA confirmation.
