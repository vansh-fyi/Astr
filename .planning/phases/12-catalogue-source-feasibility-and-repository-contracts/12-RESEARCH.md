# Phase 12: Catalogue source feasibility and repository contracts - Research

**Researched:** 2026-12-06
**Domain:** Flutter/Dart domain contracts (identity, redirects, capabilities, provenance), catalogue source-rights and capacity evidence, owner-run measurement protocol, docs/website mirror pipeline
**Confidence:** MEDIUM-HIGH (in-repo facts and OpenNGC numbers are verified this session; provider terms were re-read this session; every device, bucket-usage and provider-reply gate is owner-gated and therefore unmeasured)

**Scope update, 2026-12-08:** Sky Map is now implemented following owner approval. The catalogue research below retains its original scope and evidence. [Current Sky Map scope](../../../docs/catalogue-spec.md#13-interactive-sky-map)

**Evidence labels used throughout** (they map onto the GSD tags: `repo-verified` = VERIFIED, `primary-source` = CITED, `assumption` = ASSUMED):
`[repo-verified file:line]` = I opened the file this session, values quoted verbatim. `[primary-source URL @ 2026-12-06]` = fetched this session. `[assumption]` = not verified; the planner must confirm before it becomes a locked decision. Prototypes and candidates (source probes, capacity probes, AT-HYG, COBS, Quaero, `scripts/astr_catalogue_paths.*`) are labelled as such and are never "adopted".

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions

**Source rights policy**
- **D-01:** **Host only sources with a stated open licence; everything else is live-only.** A source that states no licence, or whose redistribution rights are unanswered or refused, is **not cleared**: its family stays discoverable through live lookup or an alias path that needs no redistribution, Astr publishes nothing derived from it, and launch scope is not reduced. Applies to PGC2003, 2MASS XSC, Legacy Surveys, Pan-STARRS, JPL SBDB packs, CelesTrak packs and Quaero-derived indexes. "Live-only" means the device queries the provider's own service and keeps only a per-device cache; Astr holds no copy.
- **D-02:** A source counts as cleared for hosting only when it states a licence that permits redistribution (candidates: OpenNGC CC BY-SA 4.0, AT-HYG CC BY-SA 4.0, Hipparcos and Gaia under the CC BY-NC 3.0 IGO position already taken, with credit and non-commercial labelling). Each cleared source still needs release-specific evidence, attribution and its share-alike or non-commercial obligations recorded in the matrix, and derived packs carry the same licence (never relabelled). Licences that cover only images (for example Legacy Surveys images CC BY) or acknowledgement-only pages do not clear a catalogue. Re-read ESA's current Gaia terms before relying on the CC BY-NC reading, since a commercial product (Stellarium Web) credits Gaia. Residual risk stays visible.
- **D-02a:** Two sources seen in comparable apps join the source matrix as candidates, not adopted: AT-HYG (David Nash, CC BY-SA 4.0, stars to magnitude 11) and COBS comet observations (CC BY-NC-SA 4.0, share-alike). Comparable apps (Asteria, Stellarium Web) credit sources but show no clearance for uncleared ones, so they are not evidence for hosting them.
- **D-03:** The owner reviews and sends the request drafts in `docs/catalogue-source-questions.md` from their own identity. Phase 12 closes with every request recorded as sent/unsent and its gate shown as open; it does not wait for replies. Replies later update the source register. Nothing is sent by Claude.
- **D-04:** Every declared object family and every search mode (exact, name, alias, prefix, typo) gets a named coverage status and rights status in the matrix. Unresolved permissions stay explicit gates, never implied coverage.

**Measurement and cost protocol**
- **D-05:** Named-phone measurements run on the owner's real iOS and Android devices, plus a recorded low-end reference class. No emulator-only figures. Phase 20 later adds release-qualification timing and is not a substitute.
- **D-06:** Zero operating cost is enforced by **design-bound ceilings**: fixed total published bytes (the 5 GB working ceiling including retained releases), a worst-case request/read model per install, and a documented operator kill switch as backstop. Alerts are not treated as a cap. The `r2.dev` versus production custom-domain gate and actual bucket usage must be verified.
- **D-07:** Budgets are **measured first, then locked**. Build the real core from cleared OpenNGC plus bright-star data, measure storage, download and read on the named devices, then lock core/index/pack numbers with headroom in the spec. The 50 MB core is a proposal, not a fixed target.

**Stable identity and migration**
- **D-08:** Astr `object_id` is an **opaque random ID** minted once, never derived from a source identifier, surviving renames, source upgrades and merges via a permanent redirect table; splits and ambiguous matches are modelled explicitly. Large upstream IDs stay strings in JSON/JS and 64-bit integers in binary. — **Reversibility:** one-way — saved references and published packs/index files embed the IDs; changing the scheme needs a redirect migration across installed data.
- **D-09:** Phase 12 must inventory and preserve through the migration boundary: the hard-coded seed IDs (`sun`, `moon`, `mercury`...), the separate SQLite DSO/star IDs in `assets/db/astr.db`, any persisted user metadata referencing objects, and GoRouter object paths that embed an ID. Inventory first, then migrate what exists; saved locations and preferences stay intact.
- **D-10:** The minting rule must keep offline builds and packs deterministic enough to reproduce and verify (planner to define the registry or seeded-mint approach).

**Repository contract shape**
- **D-11:** Lookup returns a distinct sealed result: resolved(object) | ambiguous(candidates, reason) | notFound(coverage scope) | unavailable(failure). Ambiguity is never an identity, numeric suggestions require explicit selection, and an outage or incomplete-coverage miss is never a confirmed miss.
- **D-12:** Each object carries a **typed capability set** (position, events, orbit, photometry, and so on) with validity limits and an explicit reason when absent, so unsupported objects remain discoverable (CAT-07).
- **D-13:** Phase 12 ships **contracts and migration only** as real code: domain entities, repository/provider interfaces, identity resolver and redirect boundary, with fixtures from cleared OpenNGC plus synthetic cases. Source and capacity probes remain labelled prototypes/candidates. The existing `ICatalogRepository` stays behind an adapter. No SQLite alias index or search wiring in this phase.
- **D-14:** Provenance records (source release/URL, upstream ID, retrieval time, hash, licence/attribution reference, field-level precedence) are part of the contract, and cleared fixture examples must agree with the repository/provider documentation while labelling prototypes and candidates.

**Recents and evicted objects**
- **D-15:** Define a minimal **identity record** that survives Recents eviction, kept on the device separately from the provider's cached details: Astr ID, display name, seen aliases and family only (no orbit or physical data). It keeps an evicted or saved object discoverable and displayable offline (the app can show the name and say details need a connection) and backs saved-reference migration (CAT-02). It is a per-device note of what the user opened, not a published dataset, so it is not redistribution. The planner defines the exact fields, size bound and how it interacts with the Popular index and redirects.
- **D-16:** Raise the Recents cap from **20 to 40** distinct opened objects. Opening the 41st evicts the oldest object's owned temporary details, orbits and calculations; installed packs, saved metadata and discoverability (D-15) are untouched. Retention is not validity: expired orbits and elements are refreshed under provider rules before any prediction. Temporary search responses, per-object bytes and calculation windows keep their own separate bounds. The device-storage and cache budgets set in D-07 must be measured against 40, not 20. — **Reversibility:** costly — the number appears in the spec, REQUIREMENTS (CAT-06), ROADMAP, runtime-contracts and later phases' tests; reverting touches all of them.

### Claude's Discretion
- ID minting mechanism details (D-10), sealed-type and interface naming within existing conventions (`I` prefix, `Either<Failure, T>`/`DataEnvelope` patterns), fixture selection from cleared OpenNGC, the exact set of low-end reference device class, and the structure of the coverage/rights matrix tables.

### Deferred Ideas (OUT OF SCOPE)
- Local SQLite alias index, search UI and typo/prefix behaviour: Phases 15-18 (CAT-03, CAT-04)
- Restartable builds, manifests, packs, Recents lifecycle: Phase 15 (CAT-05, CAT-06)
- Family position/event models: Phase 16 (CAT-07); object-detail progressive loading: Phase 18 (CAT-08)
- Interactive star map: next major phase after launch
- Optional written ESA Gaia/Hipparcos confirmation: remains an optional, non-gating step
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| CAT-01 | A per-family coverage/search/source-rights matrix and measured phone/storage/read budgets establish the declared extensive corpus and enforceable zero-operating-cost delivery before production adoption/publication. [repo-verified .planning/REQUIREMENTS.md:42] | Section 1 (gate state), Section 2 (matrix inputs, ESA re-read, OpenNGC numbers), Section 3 (tooling, D-05 human/automated split, D-06 owner-run steps and cost arithmetic), Validation Architecture SC1/SC2 |
| CAT-02 | Objects use one local/remote repository with stable identities, namespaced aliases, provenance and legacy-ID migration that preserves saved references and distinguishes ambiguity from identity. [repo-verified .planning/REQUIREMENTS.md:43] | Section 4 (migration inventory, real numbers), Section 5 (contract design, D-10 minting, D-15 identity record, adapter mapping), Validation Architecture SC3/SC4 |
</phase_requirements>

## Project Constraints (from CLAUDE.md and owner guardrails)

- Flutter/Dart, SDK `>=3.0.5 <4.0.0` [repo-verified pubspec.yaml:21 `sdk: ">=3.0.5 <4.0.0"`]; Riverpod, GoRouter, Cloudflare R2/D1 are fixed. Strict analyzer (`strict-casts`, `strict-inference`, `strict-raw-types`); `prefer_final_locals`; single quotes; interfaces `I...`, impls `..._impl.dart`, fallible async returns `Either<Failure, T>`; test fixtures prefixed `t`; test subject `sut`.
- Website-first pipeline (website docs -> shared Flutter design system -> screen); `website/AGENTS.md` is binding for any page edit. Never stage `.planning` or root `CLAUDE.md`; app commits and website commits stay separate; stage explicit paths; never `git add -A`.
- GSD workflow enforcement: file edits go through a GSD command (this research writes only RESEARCH.md).
- Owner rules: **never call the live Worker, D1, R2 or any production endpoint** (the Worker once exceeded the free 5M row/day D1 limit); the existing app code is mid-makeover and not an authority; docs in `docs/` are the authority; Claude sends nothing to any provider (D-03); unavailable values show `--:--` plus one info pill (not relevant to Phase 12 UI, which has none).
- `website/AGENTS.md` pitfall relevant here: "Do not describe a feature as working because a screen exists. The bundled object catalogue is tiny".

## Summary

Phase 12 closes no D0 gate on the strength of provider replies; it can close three things honestly: (1) the coverage/rights **matrix** (policy D-01 makes every uncleared source "live-only" by definition, so the matrix can be fully filled without waiting for replies), (2) a **budget lock for the cleared corpus only** (OpenNGC plus bright stars, measured on the owner's physical phones), and (3) the **repository contract and migration boundary** as real Dart code. G1 (rights) and G5 (runtime) stay open by design because their evidence is owner-sent mail and owner-run device/bucket steps. The most important planning consequence: under D-01 there is **currently no cleared table large enough to need Path 2 (static blocks)** (OpenNGC is 14,033 rows, 3.9 MB; Gaia is live-only; PGC/XSC are uncleared), so the "5 GB catalogue ceiling" and R2 read model are a design envelope for future cleared packs, not something Phase 12 can fill with real data.

The in-repo migration inventory is small and exact: 32 hard-coded seed IDs (plus the 10 `CelestialBody` enum names that `highlights_feed.dart` passes as object IDs, one of which, `pluto`, is not in the seed), 4 SQLite stars and 3 SQLite DSOs in `assets/db/astr.db` (no production consumer reads that file today), **zero** persisted user metadata that references an object (Hive boxes and GetStorage keys were all read; none do), and one GoRouter object route `/catalog/:objectId` with no external deep links. So "preserve saved references" is today a boundary with tested synthetic references, not a data migration of real user records.

For the contract, use Dart 3.0 features already used in the repo (sealed/final classes, switch expressions, records) with hand-written `Equatable` value types, **not** Freezed/extension types: extension types fail analysis at the project's language version (probe output below). Recommended minting (D-10): **random 62-bit IDs minted once into an append-only, committed ledger that is a hashed build input** (not derived from any source key, reproducible from `(sources, ledger)`), with a scope bit separating published IDs from device-minted IDs for live-only objects. D-08 is one-way; the genesis ledger for the 32+7 legacy objects and the scope-bit decision are owner checkpoints before anything ships.

**Primary recommendation:** Plan Phase 12 as five work packages: (A) matrix + register docs with a machine-checkable JSON matrix; (B) cleared-core build and capacity probe (prototype-labelled) with a physical-device harness whose results file rejects emulator runs; (C) identity domain contracts (sealed lookup result, capability set, provenance, `ObjectId`, redirect resolver, identity record) behind a `ICatalogRepository` adapter, with the legacy-ID table; (D) shared identity vectors consumed by Dart tests and a Python check, mirrored to the website; (E) docs/website update plus the exact verification chain in Section 6, with owner checkpoints for sends, devices, bucket gates and the genesis ID ledger.

## Architectural Responsibility Map

| Capability | Primary Tier | Secondary Tier | Rationale |
|------------|-------------|----------------|-----------|
| Identity resolution, redirect following, ambiguity | Device domain layer (Dart, `lib/features/catalog/domain`) | Build-time ledger (Python/Dart tool) | Resolution is pure and offline; only the ledger is produced at build time |
| ID minting for hosted objects | Build tool (owner machine / GitHub Actions) | — | Needs the append-only ledger; devices must never mint hosted IDs |
| ID minting for live-only objects | Device (scope bit = device) | — | No offline builder ever sees them; per-device note only (D-15) |
| Identity record (D-15) persistence | Device local store | — | Per-device, not published; actual store wiring is Phase 15 |
| Coverage/rights matrix | Docs + machine-readable JSON | Website page | Single source for criterion 1 and criterion 4 agreement |
| Static published bytes / read model | Object storage (R2, custom domain with cache) | Owner dashboard (kill switch) | Immutable files only; no Worker (spec s6) |
| Live lookups | Third-party services (CDS, ESA, JPL, CelesTrak) | Device cache | Device asks provider; Astr holds no copy (D-01) |
| Physical-device measurements | Owner's phones (human) | Dart probe harness (automated once installed) | D-05: no emulator-only figures |

## Standard Stack

### Core (all already in the repository; Phase 12 adds no external package)

| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| `equatable` | ^2.0.7 [repo-verified pubspec.yaml:50] | Value equality for `ObjectId`, `NamespacedAlias`, `Capability*` | `DataEnvelope`/`Provenance` already extend `Equatable` [repo-verified lib/core/data/data_envelope.dart:36,75] |
| `fpdart` | ^1.1.0 [CLAUDE.md Technology Stack] | `Either<Failure, T>` for non-lookup fallible ops (builders, stores) | Existing repository convention |
| `crypto` | ^3.0.7 [repo-verified pubspec.yaml:59] | SHA-256 for provenance `hash`, ledger head hash, fixture hashes | Already a dependency; do not add `uuid` |
| `flutter_test`, `mocktail`, `mockito` | SDK / ^1.0.4 / ^5.4.6 [CLAUDE.md] | Domain unit tests | Existing test stack |
| `sqflite_common_ffi` | ^2.3.0 [CLAUDE.md] | Desktop SQLite for the prototype core build/probe | Already used by `test/core/engine/database/*` |
| `device_info_plus` | 11.5.0 locked [repo-verified ~/.pub-cache device_info_plus-11.5.0/lib/src/model/android_device_info.dart:126 `final bool isPhysicalDevice;`] | Record `isPhysicalDevice`, model, OS in measurement results so emulator runs can be rejected | Already imported by `lib/core/platform/background_sync_handler.dart:3` |
| `integration_test` (Flutter SDK package, dev dependency) | ships with Flutter 3.35.1 [assumption: package ships in the SDK; verify with `flutter pub get`] | On-device probe run (`flutter test integration_test/... -d <device>` in profile mode) | Not present today: `pubspec.yaml` dev_dependencies contains only `flutter_test` [repo-verified pubspec.yaml:76-78]; adding it is a pubspec change the plan must list |

### Supporting
| Tool | Purpose | When to Use |
|------|---------|-------------|
| `python3 scripts/astr_catalogue_paths.py --check` / `dart run scripts/astr_catalogue_paths.dart` | Normaliser/routing/availability vectors, offline | Every task touching `docs/data/catalogue-paths-vectors.json` or normalisation; both passed this session (outputs below) |
| `node website/scripts/sync-source.mjs` (+ `--check`) | Copy manifest files byte-for-byte into `website/content/source` | After changing any file listed in `website/content/source/manifest.json` |
| `sqlite3` CLI | Inventory of `assets/db/astr.db` | Already on PATH (`/usr/bin/sqlite3`) |

### Alternatives Considered (rejected by locked decisions or by evidence)
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Hand-written sealed + `Equatable` | Freezed 3 union types | Freezed is in `pubspec` but used only for `lib/data/models/user_model.dart` [repo-verified grep: only `user_model.freezed.dart`]; feature domain code uses hand-written sealed (`astronomy_outcome.dart:7`); Freezed adds a build_runner round trip for no gain |
| `ObjectId` as `extension type` | final class wrapper | **Extension types do not compile at `>=3.0.5`** (probe below) |
| New `Availability` value for ambiguity | Distinct sealed type | Locked by D-11 |

**Installation:** none. If the plan adds the probe harness: add `integration_test: {sdk: flutter}` under `dev_dependencies` (SDK package, not a registry package).

**Version verification:** no registry package is being recommended, so no `npm view`/`pip index`/`pub` lookup applies. Language-version probe (run this session in a scratch package with `sdk: ">=3.0.5 <4.0.0"`, Dart 3.9.0):

```text
extension type ObjectId(String value) {}   ->
  error - lib/a.dart:1:11 - This requires the 'inline-class' language feature to be enabled. Try updating your pubspec.yaml to set the minimum SDK constraint to 3.3.0 or higher ... - experiment_not_enabled
sealed class R / final class A / final class B / switch expression with `A(:final v) when v > 1` / record (int, String)  ->  no diagnostics
```

## Package Legitimacy Audit

No external packages are installed or recommended by this phase, so the `gsd-tools query package-legitimacy check` gate has nothing to evaluate. `integration_test` is a Flutter SDK package (not a registry download) [assumption: confirm it resolves from the SDK]. **Packages removed due to SLOP verdict:** none. **Packages flagged SUS:** none. Any package a plan adds later (for example a Merkle/hash helper) must go through the gate before it is tagged verified.

## 1. D0 gate state (what is closed, what is open, who owns it)

Source: [repo-verified docs/catalogue-d0-report.md:172-183], the gate table headed `## 6. Remaining gates, in order`. **No gate is closed.** The report's own status line: "**Status: investigation and local prototypes delivered; the D0 release gate remains open.**" [repo-verified docs/catalogue-d0-report.md:3].

| Gate (in order) | State now | Phase 12 remit | Owner-gated remainder |
|---|---|---|---|
| G1 source rights | Open. Requests are drafts, "not sent" [repo-verified docs/catalogue-source-questions.md:1] | Fill the rights column of the matrix; apply D-01 (uncleared = live-only); add a sent/unsent status per request to the questions doc; record the ESA re-read (Section 2) | Owner sends the drafts (D-03). Replies later update the register. Gate stays open at phase close by design |
| G2 deep-source completeness (PGC, XSC, deeper surveys) | Open | Under D-01 these families are live-only, so hosting samples are not needed. Do the reconciliation that IS possible on cleared data: OpenNGC `Dup`/`NonEx` (numbers in Section 2). State "live route coverage not demonstrated" for deep families rather than sampling | Any hosted PGC/XSC pack needs G1 reply first |
| G3 final source selection | Open | Pin cleared sources: OpenNGC v20260501 (hashes in Section 2); choose the bright-star source (Hipparcos I/239 under the CC BY-NC position; AT-HYG stays candidate, see licence-chain pitfall); constellations stay "no source selected" until a source with a stated licence is chosen | Owner confirms bright-star choice if AT-HYG is wanted |
| G4 lookup proof | Open | Real local-index alias table from OpenNGC (cleared); measure it on devices. A multilevel block layout "from an approved real table" has **no cleared table large enough**: record that explicitly | Larger real table only after G1 replies |
| G5 runtime proof | Open | Write the protocol, build the probe harness, produce the results schema/validator, write owner-run bucket/domain steps with cost (Section 3) | Everything that touches a physical phone, the real network, or the Cloudflare account |
| G6 core/pack proof | Open | D-07: build one real core (cleared OpenNGC plus bright stars) as a labelled prototype artefact outside shipped assets and measure it on devices | Pack upgrade/rollback rehearsal is Phase 15 (CAT-05) |

"Safe work can continue on D1 schema and repository contracts using synthetic fixtures and cleared OpenNGC data while these determinations are pending. Production catalogue publication and a claim that D0 is fully complete cannot." [repo-verified docs/catalogue-d0-report.md:183]. The plan must therefore not edit any doc to say D0 is complete; it should say which gates Phase 12 *narrowed* and which remain owner-gated.

## 2. Source, coverage and rights inputs for the matrix

### 2.1 ESA re-read required by D-02 (retrieved 2026-12-06)

- ESA archive terms: "Data hosted in the ESA Space Science Archives are distributed under the CC BY-NC 3.0 IGO licence." And: "Prior to any commercial use by the User of any Data or Data Product, including any use or application that directly or indirectly generates a financial gain, a detailed request for authorisation/licence shall be made." Credit is "in accordance with the credit lines provided below"; also "shall not use Data or Data Products to state or imply the endorsement by ESA". The page states no redistribution clause and shows no update date. [primary-source https://www.cosmos.esa.int/web/esdc/terms-and-conditions @ 2026-12-06; fetched through a summarising fetch tool, so the quotes should be spot-checked by the owner]
- Gaia: "Gaia data are distributed under the CC BY-NC 3.0 IGO license." The page defers commercial-use wording to the archive terms. [primary-source https://www.cosmos.esa.int/web/gaia-users/license @ 2026-12-06]
- Hipparcos/Tycho: "The Hipparcos and Tycho Catalogues are distributed under the CC BY-NC 3.0 IGO licence and the Terms and Conditions for the use of these data require users to acknowledge ESA using 'Credit: ESA'." [primary-source https://www.cosmos.esa.int/web/hipparcos/catalogues @ 2026-12-06]
- **Result:** nothing changed since the D0 report (2026-10-10). The CC BY-NC reading stands. The residual risk is exactly the "directly or indirectly generates a financial gain" clause: it is wider than "no ads, purchases, tips". Keep it visible in the matrix as a residual-risk note, not as a gate; the optional written ESA confirmation stays non-gating (CONTEXT deferred list).

### 2.2 Candidate sources checked this session (candidates, not adopted)

| Candidate | Finding | Evidence |
|---|---|---|
| AT-HYG | v4.0, 2026-07-26, "over 2.5 million stars", "essentially complete to V = 11, mostly complete to V = 11.5", licence "Creative Commons Attribution-ShareAlike 4.0 International License" (v3.0+). Upstream list includes Tycho-2, **Gaia DR3, Hipparcos**, Yale BSC, Gliese-Jahreiss, IAU names. The GitHub repo is archived (2025-02-14) and moved to Codeberg. | [primary-source https://codeberg.org/astronexus/athyg @ 2026-12-06]; archived notice [primary-source https://github.com/astronexus/ATHYG-Database @ 2026-12-06] |
| COBS | Licence "Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International License"; "You may not use the material for commercial purposes"; derivatives "the same license". | [primary-source https://cobs.si/help/data_policy/ @ 2026-12-06] |
| Constellation boundaries (CDS VI/49, Delporte via Davenhall+) | CDS describes open access and points to a licence page; the licence text itself was **not read** | [primary-source search result https://cdsarc.cds.unistra.fr/viz-bin/ReadMe/VI/49 @ 2026-12-06, licence text unread] -> matrix status `no source selected` |

**Licence-chain pitfall (flag for owner, do not resolve):** AT-HYG relicenses a merge that includes Gaia DR3 and Hipparcos (CC BY-NC 3.0 IGO) under CC BY-SA 4.0. Whether that chain permits Astr to host AT-HYG-derived packs under D-02 is a legal reading, not something this research can settle. Keep AT-HYG a candidate with status "licence chain unresolved" [assumption on the legal effect]. The same applies to any other merged catalogue.

### 2.3 OpenNGC v20260501: real numbers (computed this session from the raw files)

Retrieved 2026-12-06 from `https://raw.githubusercontent.com/mattiaverga/OpenNGC/v20260501/database_files/` (read-only GET of two CSVs; raw files kept in the session scratchpad, not committed). Licence: README line 15, "OpenNGC is released under CC-BY-SA-4.0 license" [primary-source https://raw.githubusercontent.com/mattiaverga/OpenNGC/v20260501/README.md @ 2026-12-06]. A `LICENSE` file path at that tag returned HTTP 404, so the licence evidence is the README text, plus the repo page [primary-source https://github.com/mattiaverga/OpenNGC @ 2026-12-06].

| Fact | Value (computed) |
|---|---|
| `NGC.csv` | 13,969 rows, 3,876,288 bytes, SHA-256 `840fe0c9ee1332e551b2e722a0e92726cd7b157914a3d2177602832aadd3aa9e` |
| `addendum.csv` | 64 rows, 17,484 bytes, SHA-256 `1d8f0914e643ada325a5a94d88d8fefad6a4937a2f77cc34f21483af22b11983` |
| Rows | 14,033 (matches the D0 report) |
| `Dup` | 652 (651 in `NGC.csv`, 1 in the addendum). Of the 651 in `NGC.csv`, 649 name a target through `NGC`/`IC` that exists as a row; 2 name a component target with a suffix (`IC0573` -> `3058 NED02`, `IC5195` -> `7242 NED02`), so the target parser must tolerate non-numeric suffixes. No `Dup` points at another `Dup` or a `NonEx` |
| `NonEx` | 10: `IC0067, IC0068, IC1064, IC1326, IC1642, IC2688, IC2915, IC3398, IC5112, NGC0412`; 7 rows in the whole file have no RA (`IC1064` among the `NonEx`) |
| Object rows after removing `Dup` and `NonEx` | **13,371** (14,033 - 652 - 10). Never report 14,033 as an object count |
| Distinct alias strings (name + `Identifiers` + `Common names`, non-dup, case-sensitive) | 64,981 distinct strings. This is **not** comparable to the D0 report's "65,764 alias-object pairs before adding the comet"; the plan must not mix the two counts |
| Alias fan-out per object | max 11 (IC0673), 99th percentile 9, mean 4.86; longest alias 39 UTF-8 bytes; longest common name 25 bytes. A JSON record of canonical name + 8 aliases is at most 252 bytes (p99 238) |
| Messier | `M` column populated on 110 rows (one of them a `Dup`), 109 distinct values; M102 absent (matches D0 report). M45 is `Mel022` in the addendum (`M=045`, common name "Pleiades"); M40 is addendum row `M040` (type `**`). Values for `NGC0224`: `M=031`, common name "Andromeda Galaxy", identifiers include "PGC 002557"; `NGC1976`: `M=042`, "Orion Nebula" |
| Ambiguous common names (same name on more than one non-dup row) | "Eagle Nebula" -> `IC4703`, `NGC6611`; "Antennae Galaxies" -> `NGC4038`, `NGC4039`; "Siamese Twins"/"Butterfly Galaxies" -> `NGC4567`, `NGC4568`; "Eyes" -> `NGC4435`, `NGC4438`; plus "Eastern Veil", "Network Nebula" |
| Types present | G, OCl, Dup, *, Other, **, GPair, GCl, PN, Neb, HII, Cl+N, *Ass, RfN, GTrpl, GGroup, SNR, NonEx, EmN, Nova, DrkN |

**Fixture selection (Claude's discretion, recommended):** cleared-source fixtures should come from rows above: resolved single (`NGC0224` via "M31", "NGC 224", "PGC 2557", "Andromeda Galaxy"); alias in the addendum (`Mel022` via "M45", "Pleiades"); **ambiguous from a cleared source** ("Eagle Nebula" and "Antennae Galaxies" give real two-candidate cases, so the ambiguity contract does not depend on PAN-STARRS); merged (`IC0011` redirect to `NGC0281`); retired/non-existent (`IC0067`, a source-stated fact, not a miss); a `Dup` with a suffix target (`IC0573`). "PAN-STARRS" remains the reference *live-only* ambiguous name and must be a **synthetic** fixture; `C/2025 R3` is likewise a recorded-identity fixture (designation, SPK id 1004093, solution 33 as retrieved 2026-10-10 [repo-verified docs/catalogue-d0-report.md:60-63]) with **no orbital elements committed**, because SBDB redistribution is an open G1 item.

### 2.4 Draft coverage/rights matrix structure (Claude's discretion)

Use one machine-readable file, `docs/data/catalogue-source-matrix.json` [proposed new file], validated by a script and mirrored on the website page; the docs carry human tables that must equal it. Two tables:

1. **Rights register, one row per source/release:** `source`, `release_or_retrieval`, `stated_licence` (verbatim or "none found"), `evidence` (URL + retrieval date), `attribution_text`, `obligations` (SA / NC / none), `route` (`core` | `static-blocks` | `live-only` | `not-used`), `rights_status`, `request_status` (`not-needed` | `drafted-unsent` | `sent-<date>` | `replied-<date>`), `gate`.
   Controlled `rights_status` vocabulary: `cleared-stated-licence` | `cleared-under-ESA-NC-position` | `live-only-uncleared` | `candidate-not-adopted` | `not-used`.
2. **Coverage matrix, one row per family, five mode columns (exact, name, alias, prefix, typo):** each cell `{route, coverage_status, evidence_ref}` with controlled `coverage_status`: `demonstrated-on-sample` | `documented-not-tested` | `not-measured` | `unsupported-by-provider` | `no-source-selected`.

Families (from [repo-verified docs/catalogue-spec.md:23-30]): stars (bright core, deep Gaia split into two rows), deep-sky (OpenNGC core, deeper PGC/XSC/Legacy), solar system, small bodies, artificial satellites, constellations/asterisms. Every cell must be filled; "not found"/"not measured" is a valid value, blank is not. Evidence already available per cell (all prototype/candidate where labelled): OpenNGC local alias exact/prefix and one-edit prototype [repo-verified docs/catalogue-search-feasibility.md:17]; SIMBAD prefix probe, Quaero probes for `panstarrs`, `pansta*`, `panstars~1`, SATCAT name probe [repo-verified docs/catalogue-search-feasibility.md:35-41]; JPL SBDB wildcard documented, no general fuzzy guarantee [repo-verified docs/catalogue-search-feasibility.md:20]; Gaia numeric prefix/typo "Not measured" [repo-verified docs/catalogue-search-feasibility.md:19].

## 3. Existing tooling, measurements and the D-05/D-06 protocol

### 3.1 What exists

| Item | Where | Notes |
|---|---|---|
| Normaliser + routing + availability prototype (Python) | `scripts/astr_catalogue_paths.py` (481 lines), functions `normalise`, `route_query`, `availability`, `local_search`, `lookup_id`, `check_vectors`, `check_corruption` [repo-verified scripts/astr_catalogue_paths.py grep of `^def`] | `--check` is offline and passed this session: `ok   Python catalogue contracts and corruption checks` (0.27 s) |
| Dart port | `scripts/astr_catalogue_paths.dart` (187 lines) | `dart run scripts/astr_catalogue_paths.dart` passed: `ok   dart passes the shared vectors (27 reads)` (0.31 s) |
| Shared vectors | `docs/data/catalogue-paths-vectors.json`, keys `normalise` (11), `availability` (8), `routing` (5), `queries` (14) | Includes `C/2025 R3`, `c/2025 r3`, `c2025r3`, `c2025 r03` -> `C/2025R3`; `C/2025 R3-A`/`-B` -> distinct keys; `Pan-STARRS` -> `PAN-STARRS`; `PANSTARRS` routes to `name_candidates` [repo-verified docs/data/catalogue-paths-vectors.json:1-60 and queries output above] |
| Capacity/benchmark scripts | `scripts/catalogue_d0_benchmark.py`, `catalogue_d0_costs.py` (superseded), `catalogue_search_feasibility.py` | Laptop only |
| Evidence records | `docs/data/catalogue-paths-measurements.json` (keys `environment, method, local_index, static_blocks, edge_round_trip, simbad_gaia_coverage, live`), `catalogue-d0-benchmark*.json`, `catalogue-search-feasibility.json`, `catalogue-d0-costs.json` | `catalogue-paths-measurements.json` and the vectors are mirrored into the site [repo-verified website/content/source/manifest.json] |
| Device probe harness | **Not found.** No `integration_test/` directory; `integration_test` is not in `pubspec.yaml` dev_dependencies. No record of any physical device in docs apart from simulator runs (`docs/session-handoff.md:23,35`) | Wave 0 gap |
| Existing DB timing test | `test/core/engine/database/performance_test.dart` copies `assets/db/astr.db` and asserts < 100 ms on the desktop FFI path | Not a phone measurement; do not cite as one |
| Normalised key gap | The key function has no namespace dimension and folds `Pan-STARRS` to `PAN-STARRS` while `PANSTARRS` is a different key | Name-folding rules for the `name` namespace (strip hyphen?) are a Phase 18 matter; the Phase 12 contract must carry `normaliser_version` and namespace on every alias so that rule can change without an ID change |

### 3.2 D-05 named-phone protocol: human checkpoint vs automatable

| Step | Who | Notes |
|---|---|---|
| Name the devices and the low-end reference class | **Human (owner)** | Record per device: model, SoC, RAM, storage type/free bytes, OS version, network used. Recommended class definition by properties, not model: iOS = oldest supported hardware for the project's deployment target, which is **iOS 16.0** [repo-verified ios/Runner.xcodeproj/project.pbxproj:480 `IPHONEOS_DEPLOYMENT_TARGET = 16.0;`, ios/Podfile:2 `platform :ios, '16.0'`], i.e. an A11-era device; Android = lowest-RAM, eMMC-storage phone the owner can obtain, API level at or near the project minimum (`minSdk = flutter.minSdkVersion` [repo-verified android/app/build.gradle.kts:24 `minSdk = flutter.minSdkVersion`], so the exact floor depends on Flutter 3.35.1 and is [assumption] until read) |
| Install a profile/release build of the probe on the physical phones | **Human** | Debug builds are not valid for timing |
| Build probe harness, results JSON schema, validator, budget arithmetic | **Automatable** | Harness records `device_info_plus` `isPhysicalDevice`, model, OS, build mode; validator rejects `isPhysicalDevice == false` and non-profile/release builds, enforcing "no emulator-only figures" in code |
| Build the prototype core (OpenNGC non-Dup/NonEx rows + aliases + bright stars) as a SQLite file and report installed/compressed bytes | **Automatable** (desktop) | Output is a prototype artefact, not in `assets/` |
| Run: cold/warm exact and prefix alias queries (p50/p95/max over a fixed list), SQLite open time, peak RSS (`dart:io` `ProcessInfo.currentRss`/`maxRss`), file size, download of the core over the phone's real network | **Human triggers, harness measures** | Wi-Fi and cellular are separate runs; record thermal/battery state |
| R2 range-read timing and time to first byte against a **production-domain test object** | **Human (owner-run, D-06 step O3)** | Never from an agent; see 3.3 |
| Frame timing/memory during a search UI | **Out of scope** | No search UI in Phase 12; Phase 20 adds release qualification |
| Lock budgets with headroom in the spec | Automatable calculation, **human approval** | D-07: measured first, then locked |

Phase 20 timing is "not a substitute" (D-05) and Phase 12 figures are not a substitute for Phase 20.

### 3.3 D-06 owner-run steps and cost derived by reading source (nothing was called)

I did not call any Cloudflare endpoint. Cost estimates come from reading `cloudflare/worker.js` and `cloudflare/wrangler.toml`:

- The Worker header states the rule: "every D1 query here reads at most one row. D1 bills rows read, and `count(*)` on the zones table reads all 37.5M of them, over the free daily limit in one public request. Never count the table in a handler." [repo-verified cloudflare/worker.js:17-19]. Current handlers: `/health` runs `SELECT 1 AS ok FROM zones LIMIT 1` (one row) [repo-verified cloudflare/worker.js:147], `/stats` reads one `meta` row [repo-verified cloudflare/worker.js:164], `/zone/{h3}` is one indexed row, `/download` streams `zones.db` from R2 via the Worker binding (`ZONE_BUCKET.get('zones.db')`) [repo-verified cloudflare/worker.js:186]. **Even though these are now single-row, the catalogue measurements must not use any Worker route**; no catalogue step needs D1.
- Only `zones.db` is uploaded by the repo's script (`upload_to_r2.py` uploads one object, key `zones.db`) [repo-verified scripts/upload_to_r2.py:56,113-116]. Local `data/zones/zones.db` is **750,570,756 bytes** (= 715.8 MiB, the "716 MB" in the docs) [repo-verified `ls -la data/zones/zones.db`], so bucket usage is expected near 0.75 GB unless the owner uploaded other things: an inference [assumption] to be replaced by the dashboard value in O2.
- Phase 14 will rebuild the zone dataset. If both the old and rebuilt `zones.db` are retained, zone bytes become about 1.5 GB, so the shared-allowance arithmetic is: 5 GB catalogue ceiling + 1.5 GB two zone releases = 6.5 GB of the 10 GB-month free Standard storage [primary-source https://developers.cloudflare.com/r2/pricing/ @ 2026-12-06: "10 GB-month / month"; 1M Class A and 10M Class B per month free; Class A $4.50/M, Class B $0.36/M; egress free]. Headroom = 3.5 GB [calculation; assumes GB = 10^9 bytes, which Cloudflare's page does not state: assumption].

| ID | Owner-run step | Operations / cost (derived, not measured) |
|---|---|---|
| O1 | Dashboard: R2 > `astr-zones` > Settings. Record whether "Public Development URL" (`r2.dev`) is enabled and whether any custom domain is attached. `r2.dev` "is intended for non-production use cases", is "rate-limited", and has no caching/WAF/access control; those need a custom domain [primary-source https://developers.cloudflare.com/r2/buckets/public-buckets/ @ 2026-12-06]. No `r2.dev` URL or custom domain appears anywhere in the repo (grep of lib, docs, cloudflare, scripts, website content found only prose) | 0 billable operations [assumption: dashboard metadata reads are not metered] |
| O2 | Dashboard: R2 > Metrics. Record stored bytes and Class A/B operations for the last 30 days; this is "actual bucket usage" | 0 operations [assumption] |
| O3 | Choose the production domain; attach it to a **separate bucket or prefix** for the catalogue (spec s6); add a cache rule; fetch one ~1 MB immutable test object with up to 50 range requests; record `cf-cache-status`, 206/Content-Range behaviour and TTFB from each device | <= 50 Class B reads = 0.0005% of the 10M free monthly Class B allowance; 1 Class A for the upload |
| O4 | Kill-switch rehearsal on a throwaway bucket: disable `r2.dev` ("Disable", type `disallow") and "Remove domain" for the custom domain, time it, restore | 0 to 2 Class A |
| O5 | Set a Cloudflare budget alert and record that it is informational only: "Budget alerts are informational only. They do not pause or cap usage." [primary-source https://developers.cloudflare.com/billing/manage/budget-alerts/ search summary @ 2026-12-06; page itself not opened] | 0 |
| O6 | D-05 device runs | none against Cloudflare except O3 |
| O7 | Send or not send each drafted request; update the status column | none |

**What "design-bound ceilings" can and cannot promise (be honest in the spec):** published bytes are exactly bounded (`sum(file sizes) + retained releases <= 5 GB`, checkable at publish time). Read **counts** are not bounded by the design, because the bucket is public and anyone can request files. The R2 pricing page has "no spending caps" language and the free allowance is simply deducted from the bill [primary-source https://developers.cloudflare.com/r2/pricing/ @ 2026-12-06]. So the enforceable statement is an **exposure bound**: at $0.36 per million Class B reads beyond the free 10M, each additional 100M reads costs $36, and the kill switch (O4) stops further exposure but cannot refund. Worked model with assumed caps (assumptions A5-A7): if the client caps itself at 3 reads per lookup, 20 lookups per day, 30 days, that is 1,800 reads/install/month, so the free 10M reads cover about 5,555 installs; 50,000 installs at the cap would read 90M and bill (90M - 10M) x $0.36/M = **$28.80/month** [calculation]. These are illustrative; the plan must replace them with owner-chosen caps and measured cache-hit ratios. Edge-cache hits not reaching the origin are cheaper; whether range requests are served from cache is unmeasured [assumption] and is exactly what O3 measures.

**Zero-cost wording rule:** documents must not say "zero cost is guaranteed". They may say "design-bounded exposure with a documented kill switch" because the D0 report itself says "a strict zero-spend guarantee remains unproved" [repo-verified docs/catalogue-d0-report.md:168].

## 4. D-09 migration inventory (real numbers)

### 4.1 Hard-coded seed IDs (`CatalogRepositoryImpl._catalog`)

[repo-verified lib/features/catalog/data/repositories/catalog_repository_impl.dart:72-352] **32** `const CelestialObject(` entries (counted by grep and by the website page text "lists 32 objects" [repo-verified website/content/catalogue-paths.mdx:62]). Verbatim IDs, in file order:

`sun moon mercury venus mars jupiter saturn uranus neptune sirius canopus arcturus vega capella rigel procyon betelgeuse altair aldebaran orion ursa-major cassiopeia crux scorpius leo gemini andromeda cygnus lyra andromeda-galaxy orion-nebula pleiades`

By type: 2 solar-system rows typed `CelestialType.star` (`sun`) and `CelestialType.satellite` (`moon`), 7 planets, 10 stars, 10 constellations, 3 DSOs (the existing test asserts planets 7, stars 11 including the Sun, constellations 10 [repo-verified test/features/catalog/data/repositories/catalog_repository_impl_test.dart:25,41,57]). Traps:
- `andromeda` (constellation) and `andromeda-galaxy` (M31) are different objects with similar slugs.
- `ephemerisId` values collide (`moon` = 1 and `mercury` = 1) and the comment on the field says "Legacy Swiss id: only its presence marks a solar-system body, resolved by name" [repo-verified lib/features/catalog/domain/entities/celestial_object.dart:21; usage lib/features/catalog/data/services/visibility_service_impl.dart:30-33 `object.ephemerisId == null ? null : CelestialBody.values.asNameMap()[object.name.toLowerCase()]`]. The new contract must not carry `ephemerisId`; solar-system capability resolves by body identity.
- Constellations carry a single `ra`/`dec` and are treated as a fixed point by the visibility graph [repo-verified lib/features/catalog/presentation/providers/visibility_graph_notifier.dart:64]: the capability set must mark constellation `position` as "centre point only".
- `CelestialBody` has ten values `sun, moon, mercury, venus, mars, jupiter, saturn, uranus, neptune, pluto` [repo-verified lib/features/astronomy/domain/entities/celestial_body.dart:1-11]. `highlights_feed.dart` opens the sheet with `objectId: h.body.name` [repo-verified lib/features/dashboard/presentation/widgets/highlights_feed.dart:79]. So the legacy-ID table needs these ten strings as well: nine are seed IDs; **`pluto` is not in the seed**, so today a Pluto highlight yields `missingCoverage`.

### 4.2 SQLite DSO and star IDs in `assets/db/astr.db`

[repo-verified `sqlite3 assets/db/astr.db`, file 32,768 bytes, listed in pubspec assets at pubspec.yaml:118 and tracked in git: `git ls-files assets/db` -> `assets/db/.gitignore, assets/db/astr.db, assets/db/cities.json`]:

```sql
CREATE TABLE stars (id INTEGER PRIMARY KEY, hip_id INTEGER NOT NULL, ra REAL NOT NULL, dec REAL NOT NULL, mag REAL, name TEXT, bayer TEXT, constellation TEXT);
CREATE TABLE dso (id INTEGER PRIMARY KEY, messier_id TEXT, ngc_id TEXT, type TEXT, ra REAL NOT NULL, dec REAL NOT NULL, mag REAL, name TEXT, constellation TEXT);
```

| Table | Rows | `id` range | Content (verbatim `select *`) |
|---|---|---|---|
| `stars` | **4** | 1-4 | `1\|32349\|101.287\|-16.716\|-1.46\|Sirius\|Alpha CMa\|Canis Major`, `2\|91262\|279.234\|38.783\|0.03\|Vega\|Alpha Lyr\|Lyra`, `3\|27989\|88.793\|7.407\|0.5\|Betelgeuse\|Alpha Ori\|Orion`, `4\|11767\|37.95\|89.26\|2.0\|Polaris\|Alpha UMi\|Ursa Minor` (`hip_id` = Hipparcos number) |
| `dso` | **3** | 1-3 | `1\|M31\|NGC224\|Galaxy\|10.685\|41.269\|3.44\|Andromeda Galaxy\|Andromeda`, `2\|M42\|NGC1976\|Nebula\|83.82\|-5.391\|4.0\|Orion Nebula\|Orion`, `3\|M45\|\|Cluster\|56.75\|24.117\|1.6\|Pleiades\|Taurus` |

Findings: row ids `1..4` and `1..3` overlap each other (`DSO.fromMap` stringifies as `id: map['id'].toString()` [repo-verified lib/core/engine/models/dso.dart:45]), so a bare legacy id of "1" is ambiguous without a namespace; use `legacy-sqlite-star` and `legacy-sqlite-dso` namespaces. Sirius, Vega, Betelgeuse, M31, M42, M45 exist in **both** the seed and the SQLite file with **slightly different values** (Vega dec 38.784 vs 38.783; M31 ra 10.68 vs 10.685; Pleiades constellation "Taurus"), so redirects are merges by namespace key (HIP number, Messier number), never by position (spec: "Positional proximity alone is insufficient evidence to merge sources" [repo-verified docs/catalogue-spec.md:65]). Polaris exists only in SQLite. Schema opens as `openDatabase(dbPath, version: 1)` and copies the asset only if the file is absent [repo-verified lib/core/engine/database/database_service_mobile.dart:50-52 `openDatabase(` ... `version: 1,`], so an existing install never receives a changed asset; Phase 12 must not rely on changing `assets/db/astr.db`.

**Production consumers of this SQLite path: none found.** `DsoRepository`, `StarRepository` and `DatabaseService` are referenced only by their own files, `database_service.dart` (`_dbName = 'astr.db'`) and tests (`test/core/engine/database/*`) [repo-verified grep of `lib`]. There are also two different `CelestialObject` classes: `lib/features/catalog/domain/entities/celestial_object.dart` (the one the UI uses) and `lib/core/engine/models/celestial_object.dart` (base of `DSO`/`Star`). The migration table lists the SQLite IDs for completeness; the adapter does not need to read the SQLite file in Phase 12 (D-13: no SQLite alias index).

### 4.3 Persisted user metadata that references objects

All stores were opened this session; **none holds an object reference**:

| Store | Contents | Object refs |
|---|---|---|
| Hive `prefs` (`Box<String>`) | opened in `initHive` [repo-verified lib/hive/hive.dart:14]; no `Hive.box('prefs')` reader found in `lib` | none found |
| Hive `settings` | single key `tos_accepted` [repo-verified lib/features/profile/data/repositories/settings_repository.dart:19 `static const String _kTosAcceptedKey = 'tos_accepted';`] | none |
| Hive `locations` (`SavedLocation`, typeId 1) | `id, name, latitude, longitude, bortleClass, createdAt, placeName` [repo-verified lib/features/profile/domain/entities/saved_location.dart:6-37] | none |
| Hive `weatherCache`, `zoneCache` | weather/zone entries | none |
| GetStorage | `observer_last_location_v1` (and legacy `last_latitude`, `last_longitude`, `last_location_name`) [repo-verified lib/features/context/data/last_location_store.dart:23-46]; `gps_reminder_v1` [repo-verified lib/features/context/data/gps_reminder_store.dart:6] | none |
| SQLite `locations` table | `id TEXT PRIMARY KEY, name, latitude, longitude, h3Index, lastViewedTimestamp, isPinned, createdAt` [repo-verified lib/features/profile/data/datasources/location_database_service.dart:39-48] | none |

So there are no real saved object references, no Recents and no Popular implementation today (CAT-06 is Phase 15). The CAT-02 "preserve saved references" obligation is implemented as a **tested boundary** (a `SavedObjectReference` carrying `objectId` plus caller metadata, migrated through the redirect table with metadata untouched) exercised by synthetic stored references, and saved locations and preferences are verified untouched by the migration tests.

### 4.4 GoRouter and object-ID consumers

- Route: `GoRoute(path: '/catalog', ... routes: [GoRoute(path: ':objectId', ... ObjectDetailScreen(objectId: objectId))])` [repo-verified lib/app/router/app_router.dart:123-136; path parameter read at :132 `state.pathParameters['objectId']!`]. Pushed from `catalog_screen.dart:55` `.push('/catalog/${state.objects[i].id}')`.
- **No external deep links**: the Android manifest's only intent filter is MAIN/LAUNCHER [repo-verified android/app/src/main/AndroidManifest.xml:31-34], and `ios/Runner/Info.plist` has 0 matches for `CFBundleURLTypes`/`applinks`. So the old slug paths exist only inside running app instances and tests; the route must still accept a legacy slug and redirect to the canonical ID so any in-memory/restored navigation state and tests keep working.
- ID consumers: `ObjectDetailNotifier` family keyed by `objectId` [repo-verified lib/features/catalog/presentation/providers/object_detail_notifier.dart:63-80], `visibility_graph_notifier.dart:28-54,168` (family by `objectId`), `rise_set_provider.dart:129` (`identity: '${site.timeZoneId}|${object.id}'`), `object_detail_screen.dart:29-34,125`, `visibility_graph_widget.dart:37-38,101`, `celestial_detail_sheet.dart:41-49,83`, `highlights_feed.dart:79`, and `catalog_repository_impl.dart:57,382` (`object.id == id`, `object.id != id` corrupt check). These are in-memory keys, not persisted.
- Tests that hard-code slugs (need an updated fixture source, not silent breakage): `test/features/catalog/visibility_fixtures.dart`, `catalog_repository_impl_test.dart`, `object_detail_notifier_test.dart`, `object_input_state_test.dart`, `object_detail_screen_test.dart`, `object_list_item_test.dart`, `visibility_graph_widget_test.dart`, `celestial_detail_sheet_test.dart`, `test/core/engine/database/star_repository_test.dart`, `jpl_observing_ephemeris_test.dart` [repo-verified grep, 10 files].
- The website page quotes `catalog_repository_impl.dart` via `<SourceExcerpt ... symbols={["CatalogObjectSource", "getObjectData"]} />` [repo-verified website/content/catalogue-paths.mdx near the end], and that file is in the sync manifest. A refactor that renames or moves those symbols **fails the website build**.

### 4.5 Two `IAstroEngine` interfaces (spec s3)

`lib/core/engine/interfaces/i_astro_engine.dart:12` (`Future<Result<HorizontalCoordinates>> calculatePosition(CelestialObject, Location, DateTime)` returning the engine-local `Result`, used only by `lib/core/engine/astro_engine.dart` and its tests) and `lib/features/astronomy/domain/repositories/i_astro_engine.dart:10` (`Either<Failure, CelestialPosition>` family, plus `IQualifiedAstroEngine` at :44; imported by 12 `lib` files and 9 test files listed by grep). The live app path is the second one (`jpl_astro_engine.dart`). The first (`AstroEngine`) has no production caller (only `test/core/engine/*` and `integration_test.dart` instantiate `AstroEngine()`). Phase 12's only obligation (spec s3: "Inventory callers and unify behind an adapter before replacing implementations") is the **inventory**; the catalogue contract should expose capabilities and not depend on either interface. `docs/next-steps.md` marks `core/engine` as "Audit and adapt" and the catalogue "Replace data path, adapt presentation" [repo-verified docs/next-steps.md:101,108]: do not invest in the duplicate engine.

## 5. Dart contract design inputs (D-10, D-11, D-12, D-14, D-15)

### 5.1 Language and conventions

- Usable at the project's language level (3.0): `sealed`/`final`/`base` class modifiers, switch expressions with patterns, records, `if-case`. Already used: `sealed class AstronomyOutcome<T>` with `final class` variants [repo-verified lib/features/astronomy/domain/entities/astronomy_outcome.dart:7-34], `sealed class Result<T>` [repo-verified lib/core/engine/models/result.dart:5], `sealed class LaunchResult` [repo-verified lib/features/splash/domain/entities/launch_result.dart:6], and a switch expression over `Availability` [repo-verified catalog_repository_impl.dart:410-414]. **Not usable**: extension types (needs 3.3), wildcard `_` variables, null-aware collection elements (probe above showed the first fails).
- Existing vocabulary to reuse, quoted verbatim [repo-verified lib/core/data/data_envelope.dart:5-33]:
  `enum Availability { available, partial, stale, missingCoverage, confirmedAbsence, unavailable, corrupt }` and `enum FailureReason { offline, timeout, denied, rateLimited, providerUnavailable, malformedResponse, unsupportedRequest, persistenceFailure }`; `Provenance({required String provider, required int schemaVersion, String? upstreamId, String? release, String? modelVersion, DateTime? fetchedAt, DateTime? coveredFrom, DateTime? coveredUntil, String? hash})` (`data_envelope.dart:36-50`). D-14 asks for source release/URL, upstream ID, retrieval time, hash, licence/attribution reference and field-level precedence: `Provenance` already has release, upstreamId, fetchedAt, hash. **Reuse it for the per-record envelope and add a catalogue-specific `SourceRecord` (namespace, upstreamId, release, url, retrievedAt, sha256, licenceRef, attributionRef) plus a `FieldPrecedence` map**, rather than widening the shared `Provenance` (it is mirrored to the website and consumed by zone/weather code).
- `ICatalogRepository` today [repo-verified lib/features/catalog/domain/repositories/i_catalog_repository.dart:9-35]: `getObjectsByType`, `getObjectById`, `getObjectData(String id) -> Future<DataEnvelope<CelestialObject>>`, `getAllObjects`. Its doc comment already encodes the rule "A miss in a source that does not cover the whole catalogue (the bundled seed) is `Availability.missingCoverage`, never proof of absence".
- Existing notifier tests and the website excerpt pin `CatalogObjectSource` and `getObjectData`: keep those names and behaviour; the adapter wraps them.

### 5.2 Recommended names and shapes (Claude's discretion; all new, under `lib/features/catalog/domain/`)

| Concept | Recommended type | Notes |
|---|---|---|
| Opaque ID (D-08) | `final class ObjectId extends Equatable` wrapping a 13-character Crockford Base32 string (62 random bits + scope bit, see 5.3); `ObjectId.tryParse` validates charset and length | A final class, not an extension type. Never an `int` in Dart domain code (web/JS cannot hold 64 bits; the spec rule "Never coerce ... through a floating-point number" applies [repo-verified docs/catalogue-spec.md:63]). Route params and Hive/JSON use the string; binary uses `u64` |
| Namespaced alias | `NamespacedAlias({required AliasNamespace namespace, required String text, required String key, required String normaliserVersion, String? language})` | Namespaces enumerated: `name`, `messier`, `ngc`, `ic`, `pgc`, `hip`, `gaiaDr3`, `sbdb`, `norad`, `satcat`, `legacySeed`, `legacySqliteStar`, `legacySqliteDso` (extendable; unknown future namespaces must deserialise to an explicit `unknown` rather than throw) |
| Lookup result (D-11) | `sealed class CatalogLookup` with `final class CatalogResolved(CatalogObject object, Provenance provenance)`, `CatalogAmbiguous(List<CatalogCandidate> candidates, AmbiguityReason reason)`, `CatalogNotFound(CoverageScope scope)`, `CatalogUnavailable(FailureReason reason, {String? message})` | `AmbiguityReason { sharedCommonName, splitIdentity, bareNumber, aliasCollision }` (bare number is the spec's "choose namespace" case). `CoverageScope({required Set<String> sourceReleases, required QueryMode mode, required bool complete, required bool truncated})`; expose `bool get isConfirmedMiss => complete && !truncated`. Test invariant: an outage is always `CatalogUnavailable`, never `CatalogNotFound`; an incomplete scope never reports `isConfirmedMiss` |
| Repository contract | `abstract interface class ICatalogLookup { Future<CatalogLookup> resolveId(ObjectId id); Future<CatalogLookup> resolveAlias(NamespacedAlias alias); }` (and a candidate-search method signature deferred to Phase 18, stubbed as "unsupported query" capability) | Keeps `Either<Failure,T>` for builders/stores; lookup deliberately does not use `Either` because D-11 makes failure a variant |
| Adapter | `LegacyCatalogLookupAdapter implements ICatalogLookup` wrapping `ICatalogRepository` + the legacy-ID table | Mapping, tested exhaustively per `Availability`: `available` -> `CatalogResolved`; `missingCoverage` -> `CatalogNotFound(scope: bundled-seed, complete: false)`; `confirmedAbsence` -> `CatalogNotFound(scope.complete = true)`; `partial` -> `CatalogResolved` with partial flag or `CatalogUnavailable` per payload (decide in plan; never `NotFound`); `stale` -> `CatalogResolved` with `stale` freshness; `unavailable` -> `CatalogUnavailable(reason)`; `corrupt` -> `CatalogUnavailable(malformedResponse)` (never a miss) |
| Capabilities (D-12) | `enum ObjectCapability { position, riseSet, orbit, photometry, observingWindow }` and `sealed class CapabilityStatus` -> `final class CapabilitySupported(ValidityLimit validity)` / `final class CapabilityUnsupported(CapabilityAbsenceReason reason)` | Spec s9: "Every object declares capabilities independently: identity, position, rise and set, brightness estimate, observing window. Missing capabilities have reasons." [repo-verified docs/catalogue-spec.md:201]; identity is always present so it is not an enum value. `CapabilityAbsenceReason { noEphemeris, noPosition, noPhotometry, noOrbitSolution, notModelledYet, familyUnsupported, sourceLacksField }`. `ValidityLimit` carries interval/epoch/frame (records are fine). Legacy adapter derives: body ephemeris if `ephemerisId != null`, fixed direction if `ra`/`dec` present, otherwise unsupported with reason, matching `ObjectInputUnsupported` [repo-verified lib/features/catalog/presentation/providers/rise_set_provider.dart:71-78,144-147] |
| Object | `CatalogObject({ObjectId id, ObjectFamily family, String? subtype, String displayName, List<NamespacedAlias> aliases, Map<ObjectCapability, CapabilityStatus> capabilities, ObjectStatus status, int recordVersion})`; `enum ObjectStatus { active, merged, retired }` | Families from spec s2: `star, deepSky, solarSystem, smallBody, artificialSatellite, constellation`. Legacy `CelestialObject` stays the UI entity; the adapter converts |
| Redirects | `sealed class IdentityRedirect`: `MergedInto(ObjectId target)`, `SplitInto(List<ObjectId> targets)`, `Retired(String reason)`; resolver `ObjectId resolve(...)` with a **depth cap (suggest 8) and cycle detection**, producing `CatalogUnavailable(malformedResponse)` on violation; `SplitInto` yields `CatalogAmbiguous(splitIdentity)`; `Retired` yields `CatalogResolved` with status `retired`, because retirement is a source-stated fact, not a miss |
| Identity record (D-15) | see 5.4 | |
| Saved reference boundary | `SavedObjectReference({ObjectId id, DateTime savedAt, Map<String, Object?> metadata})`; `ILegacyReferenceMigrator.migrate(...)` returns the same metadata with a canonical `id` | No stored data to migrate today (4.3); tested with synthetic input |
| Single constants | `CatalogueLimits.recentsCap = 40`, `identityRecordMaxBytes`, `redirectMaxDepth` in one file | D-16 is "costly" to revert: one named constant referenced by tests and docs reduces the number of places the digit appears |

### 5.3 D-10 minting recommendation (D-08 is **one-way**)

Requirements to hold at once: opaque and random, never derived from a source key (D-08), but offline builds and packs must be "deterministic enough to reproduce and verify" (D-10).

| Option | Reproducible | Satisfies D-08 | Verdict |
|---|---|---|---|
| **A. Random mint once into an append-only ledger committed as a hashed build input** (recommended) | Yes: same `(sources, ledger)` gives identical IDs; a build can verify "no existing key changed ID" | Yes: the ID is random and only recorded against the source key | Adopt |
| B. Seeded PRNG stream in canonical order | Yes, until inputs change | Marginal: an object's ID depends on processing order, so adding an object earlier in sort order shifts later IDs and breaks "minted once, survives" | Reject |
| C. HMAC/hash of `(namespace, key)` | Yes | **No**: derived from a source identifier | Reject |

Option A details:
- Ledger line (JSONL, UTF-8, append-only): `{"id":"<13-char>","ns":"<namespace>","key":"<upstream key as string>","minted_in":"<release>","kind":"mint|merge|split|retire","target":["<id>"]}`. Merges, splits and retirements are appended as ledger lines, so the **permanent redirect table is the projection of the ledger** (no second source of truth). Build rules: every build reads the ledger, mints only for unseen `(ns,key)` in canonical order using `Random.secure()` / `secrets`, rejects collisions against the whole ledger, writes new lines, and records the ledger's SHA-256 in the release manifest (hash field in `Provenance`/manifest, CAT-05 later). Test mode uses a seeded generator and a `fixture` flag so fixture IDs can never be mistaken for shipped IDs.
- Entropy and shape: 62 random bits plus 1 scope bit give a positive signed 64-bit value, so SQLite `INTEGER` (signed 64-bit) stores and sorts it without sign tricks; the Worker code in this repo already documents that "SQLite/D1 stores INTEGER as signed" [repo-verified cloudflare/worker.js:214]. Collision risk with 10^7 hosted objects is about n^2/2^63 = 1.1e-5 before the ledger check, and zero after it [calculation]. Text form is 13 Crockford Base32 characters (13 x 5 = 65 bits); JSON/JS carry the string, binary carries `u64`.
- **Scope bit (decision needed before publication, flagged A3):** live-only objects (a comet from SBDB, a Gaia source, a satellite) are never seen by the offline builder, so they cannot get a ledger ID, yet D-15 needs an Astr ID for their identity record. Recommended: a device mints a random ID with scope bit = 1 on first open of a live-only object and stores it with its provider-key alias; hosted IDs have scope bit = 0 and are never minted on devices; if the object later enters a hosted pack, a device-local redirect maps the device ID to the hosted ID. D-08 says IDs are minted "once"; this keeps that true per scope. It must be confirmed because it is one-way once an ID is embedded.
- **Genesis mint (owner checkpoint):** the 32 seed objects, the SQLite-only star Polaris and `pluto` need IDs now because the legacy-ID table ships in app code. These are real IDs that cannot be changed later; generate them once, show the table to the owner, then commit. Fixture IDs must be clearly different from genesis IDs.
- Trade-offs to state in the plan: the ledger is irreplaceable state (loss = loss of identity continuity); keep it in git, include its hash in manifests, and publish a copy with each release. Size is trivial (about 40 bytes per line, so 13,371 OpenNGC lines is about 0.5 MB text).

### 5.4 D-15 identity record: recommended fields, bound and interactions

```text
IdentityRecord v1 (JSON object, UTF-8, serialised size <= 512 bytes)
  v        int                  schema version
  id       string(13)           ObjectId at time of last write (resolved through redirects on every read)
  family   enum                 star | deepSky | solarSystem | smallBody | artificialSatellite | constellation
  name     string <= 64 bytes   display name
  aliases  [ {ns, text <= 48 bytes} ] at most 8, "seen" = user typed or opened them
```

- D-15 limits the record to ID, display name, seen aliases and family; no timestamps, orbit or physical data. The container that holds records (Phase 15) owns recency/ordering. At least one alias must be a routable provider-key alias for a live-only object (for example `{ns: sbdb, text: "C/2025 R3"}`) so the app can say "details need a connection" and re-fetch.
- Evidence for the bound: in OpenNGC the worst object has 11 aliases and the longest alias is 39 bytes; an 8-alias JSON record is at most 252 bytes (p99 238) (Section 2.3). A 512-byte cap leaves roughly 2x headroom. Recommended container cap: 1,000 identity records (about 0.5 MB), evicting unreferenced records least-recently-written first; records referenced by a saved reference are never evicted [assumption: A4, owner/planner to confirm the numbers; saved references have no implementation yet].
- **Popular index interaction:** the bundled Popular index (name/alias to ID, replaced atomically per spec s7) is authoritative for display fields when the object is in it; the identity record is the offline fallback when it is not (evicted or live-only object). Never duplicate Popular metadata into the record unless the user opened the object.
- **Redirect interaction:** read path resolves `record.id` through the redirect table on every read; on `MergedInto` rewrite the record to the target and union aliases up to the cap; on `SplitInto` keep the record and show an ambiguity choice; on `Retired` show the name with a "no longer catalogued" state. Because redirects are permanent (D-08), an old record can always be resolved.
- It is a per-device note, not a published dataset (D-15); it must not be written into packs or telemetry, and raw search text must not be logged (spec s10 operational rule).

## Architecture Patterns

### System architecture (data flow for one lookup, Phase 12 scope = the left half)

```
 typed text / route param /catalog/:objectId
          |
          v
   normalise (versioned)  --> namespaced alias key
          |
          v
   IdentityRedirects ---- legacy slug / sqlite id / merged id ----> canonical ObjectId
          |                                  (depth cap, cycle -> Unavailable)
          v
   ICatalogLookup (new, sealed result)
     |-- LegacyCatalogLookupAdapter --> ICatalogRepository (seed, unchanged)
     |-- [Phase 15/18] local index, static blocks, live adapters (not built here)
          |
          v
  CatalogResolved | CatalogAmbiguous | CatalogNotFound(scope) | CatalogUnavailable(reason)
          |
          v
   IdentityRecord store (D-15)  <-- written when an object is opened (Phase 15 wires it)
```

### Recommended file layout (all new files are domain-only; no widgets)

```
lib/features/catalog/domain/identity/
  object_id.dart             # ObjectId (final class), codec, scope bit
  namespaced_alias.dart
  catalog_lookup.dart        # sealed CatalogLookup + AmbiguityReason + CoverageScope
  catalog_object.dart        # CatalogObject, ObjectFamily, ObjectStatus
  capability.dart            # ObjectCapability, CapabilityStatus, CapabilityAbsenceReason
  source_record.dart         # D-14 provenance additions
  identity_redirects.dart    # MergedInto/SplitInto/Retired + resolver
  identity_record.dart       # D-15 + size check
  catalogue_limits.dart      # recentsCap = 40, bounds
lib/features/catalog/domain/repositories/i_catalog_lookup.dart
lib/features/catalog/data/legacy/legacy_catalog_lookup_adapter.dart
lib/features/catalog/data/legacy/legacy_id_table.dart       # seed + sqlite + CelestialBody names
docs/data/catalogue-identity-vectors.json                    # shared fixtures (Dart + Python)
docs/data/catalogue-source-matrix.json                       # D-04 matrix (proposed)
test/features/catalog/domain/identity/*_test.dart
```

### Anti-patterns to avoid
- Reporting OpenNGC row counts as object counts (Dup/NonEx); treating a seed miss or provider outage as `CatalogNotFound` with `isConfirmedMiss`.
- Merging seed and SQLite "Vega" by coordinates; hashing a source key into an ID; storing IDs as `int` in Dart/JSON.
- Presenting prototypes (`scripts/astr_catalogue_paths.*`, capacity probes) or candidates (AT-HYG, COBS, Quaero) as adopted in docs, website text or tests.
- Editing `assets/db/astr.db` or its loader to "migrate" (the asset is copied only if the file is absent).

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Value equality/hash for IDs and aliases | Manual `==`/`hashCode` everywhere | `Equatable` (already used) | Matches `DataEnvelope`/`Provenance` |
| SHA-256 for hashes | Custom digest | `package:crypto` (already a dependency) | Provenance hash and ledger head hash |
| Typed outcome unions | Freezed or ad-hoc flag objects | Hand-written `sealed`/`final` classes | Compiles at the project language level and matches `AstronomyOutcome` |
| Designation normalisation | A new normaliser | Extend `scripts/astr_catalogue_paths.*` and its shared vectors | One grammar, two passing implementations already |
| Cost "guarantees" | An alert-based cap claim | Design-bound byte ceiling + exposure arithmetic + kill switch | Cloudflare provides no spend cap; alerts do not pause usage |
| Legacy-ID handling in screens | Conditionals in each consumer | One legacy-ID table plus the redirect resolver, applied at the route and the adapter | 12+ consumers key by id |

**Key insight:** every one of these has an existing in-repo or SDK answer; Phase 12 should add types and tests, not subsystems.

## Common Pitfalls

### Pitfall 1: Dup/NonEx inflate counts and break lookups
**What goes wrong:** 14,033 reported as objects; "IC 67" returns not-found although OpenNGC states it does not exist; `IC0573` Dup target parse crashes on `3058 NED02`.
**How to avoid:** count 13,371 objects; `Dup` becomes an alias redirect to the target; `NonEx` becomes a retired identity (source-stated fact); target parser accepts a suffix. **Warning signs:** `int.parse` on the `NGC`/`IC` column.

### Pitfall 2: Share-alike and non-commercial obligations on derived packs
**What goes wrong:** a pack from OpenNGC (CC BY-SA 4.0) or Hipparcos (CC BY-NC 3.0 IGO) is relabelled or published without attribution/obligation text; AT-HYG (BY-SA) merged with Gaia/Hipparcos (NC) is treated as clearly SA. **How to avoid:** carry licence and attribution on every provenance record (`licenceRef`, `attributionRef`) and in the matrix; derived packs keep the source licence (D-02); AT-HYG stays a candidate with an unresolved licence chain.

### Pitfall 3: Comet designations
**What goes wrong:** `C/2025 R3`, `c2025r3`, `c2025 r03` fail to share a key, or fragments collapse. **How to avoid:** reuse the existing grammar and vectors (they already pass); add ID-level fixtures asserting `C/2025 R3-A` and `-B` are two aliases and (when both exist) two objects; remember `73P-B` and `2024 YR4` route to `small_body` by the current routing vectors [repo-verified queries output], and that interstellar `3I/ATLAS`-style designations are **not** matched by the comet regex `([CPDXAI])/?(\d{4})...` [repo-verified scripts/astr_catalogue_paths.py:43-50], an existing normaliser gap the plan should record as unverified rather than assume handled.

### Pitfall 4: PAN-STARRS is a name, not an identity
**What goes wrong:** one comet is returned for "PAN-STARRS". Quaero reported a total of 393 to 394 candidates for the three probes [repo-verified docs/catalogue-search-feasibility.md:38-41]. **How to avoid:** `CatalogAmbiguous(sharedCommonName)` with candidates, never `Resolved`; and a name key difference (`PAN-STARRS` vs `PANSTARRS`) is carried as two aliases of one namespace, not collapsed by accident.

### Pitfall 5: Outage or incomplete coverage reported as a miss
**What goes wrong:** the bundled seed's silence, a timeout, or an HTTP-200 error payload becomes "not found". **How to avoid:** the adapter table in 5.2; tests for each `Availability` and each `FailureReason`; `isConfirmedMiss` only for `complete && !truncated`. "Never use HTTP success as a completeness flag" [repo-verified docs/catalogue-spec.md:96].

### Pitfall 6: Website build breaks on a refactor
**What goes wrong:** renaming `CatalogObjectSource`/`getObjectData` fails `npm run build` because the page quotes them by symbol; adding a second `CodeTabs` or a third panel fails `check-docs`. **How to avoid:** keep the symbols or update the page in the same change; run the sync tool after editing any manifest file; `catalogue-paths.mdx` must keep exactly one `<CodeTabs ... second={...}>`.

### Pitfall 7: Measuring on the wrong thing
**What goes wrong:** the desktop FFI timing test or a simulator is reported as a phone figure; the dev server owns `website/.next` while building. **How to avoid:** the results validator rejects non-physical/non-profile runs; run website gates in a scratch copy when the owner's dev server is up (precedent: Phase 11 plan 13 summary recorded "Website gates run in a scratch copy (symlinked repo, rsynced website) while the owner's dev server owns website/.next" [repo-verified .planning/phases/11-astronomy-contract-completion/11-13-SUMMARY.md:28]).

### Pitfall 8: Stale 20-object statements
**What goes wrong:** a doc still says 20. **How to avoid:** see Section 7; one stale string remains today.

### Pitfall 9: Shipping fixture or probe artefacts
**What goes wrong:** the prototype core or fixture ledger ends up in `assets/` or is cited as the shipped catalogue. **How to avoid:** put probe output under `docs/data/` evidence or scratch, keep fixture IDs flagged `fixture`, and keep the website wording "prototype"/"candidate" (the page already says "None of the three paths is built into the app" [repo-verified website/content/catalogue-paths.mdx:34]).

## Code Examples

Sealed lookup result and an exhaustive consumer (language-level verified by the probe; repo precedent `astronomy_outcome.dart:7-34`):

```dart
// Proposed shape (not yet in the repository). Compiles at sdk >=3.0.5.
sealed class CatalogLookup { const CatalogLookup(); }

final class CatalogResolved extends CatalogLookup {
  const CatalogResolved(this.object, this.provenance);
  final CatalogObject object;
  final Provenance provenance; // reuse lib/core/data/data_envelope.dart
}

final class CatalogAmbiguous extends CatalogLookup {
  const CatalogAmbiguous(this.candidates, this.reason);
  final List<CatalogCandidate> candidates; // never an identity
  final AmbiguityReason reason;
}

final class CatalogNotFound extends CatalogLookup {
  const CatalogNotFound(this.scope);
  final CoverageScope scope;
  bool get isConfirmedMiss => scope.complete && !scope.truncated;
}

final class CatalogUnavailable extends CatalogLookup {
  const CatalogUnavailable(this.reason, {this.message});
  final FailureReason reason; // quoted enum above; an outage is never NotFound
  final String? message;
}

String describe(CatalogLookup r) => switch (r) {
      CatalogResolved(:final object) => object.displayName,
      CatalogAmbiguous(:final candidates) => 'Choose one of ${candidates.length}',
      CatalogNotFound(:final isConfirmedMiss) => isConfirmedMiss ? 'Not in this catalogue release' : 'Not in the covered sources',
      CatalogUnavailable() => 'Unavailable',
    };
```

Adapter test pattern (one test per `Availability` value, so a new enum value fails the exhaustive switch at compile time rather than silently becoming a miss):

```dart
test('missingCoverage is never a confirmed miss', () async {
  final CatalogLookup r = await sut.resolveId(legacyId('pluto')); // seed does not list it
  expect(r, isA<CatalogNotFound>());
  expect((r as CatalogNotFound).isConfirmedMiss, isFalse);
});
```

## Runtime State Inventory

Not a rename or data migration of existing runtime records (no persisted object references exist, Section 4.3), but the ID-scheme change touches state that survives code edits:

| Category | Items Found | Action Required |
|----------|-------------|-----------------|
| Stored data | Hive `prefs/settings/locations/weatherCache/zoneCache`, GetStorage keys, SQLite `locations`, `assets/db/astr.db` copy in each install's documents directory: **no object references**. The installed `astr.db` copy is never replaced because the loader copies only if absent | None for user data; do not modify `assets/db/astr.db`; migration is code-only (redirect table) |
| Live service config | R2 bucket `astr-zones` holds `zones.db` only per the upload script; public-access state and any custom domain unknown | Owner steps O1/O2; no repo change |
| OS-registered state | `workmanager` background sync registered tasks reference weather prefetch, not objects [CLAUDE.md component table] | None |
| Secrets/env vars | None are named for objects | None |
| Build artifacts | `website/content/source/**` byte-copies of manifest files; `.mocks.dart` files for catalogue tests (`test/features/catalog/**/*.mocks.dart`) | Run sync after editing manifest files; regenerate mocks only if an interface they mock changes |

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Hosted Worker/D1 alias index | No catalogue server: local index, static blocks, live lookups | 2026-10-10 [repo-verified docs/catalogue-d0-report.md:23-25] | Cost model is storage bytes plus R2 reads |
| "Host what is fetchable" | Host only sources with a stated open licence (D-01), others live-only | 2026-12-06 (CONTEXT) | Path 2 has no cleared large table today |
| Recents cap 20 | 40 | 2026-12-06 (D-16) | One stale string left (Section 7) |
| `ICatalogRepository.getObjectData` envelope | Sealed `CatalogLookup` behind an adapter | This phase | Ambiguity gets its own type |

**Deprecated/outdated:** slug IDs as identities; the first D0 report's hosted-search scenario table (superseded, kept as record); the `AstroEngine` interface under `lib/core/engine/interfaces` (no production caller).

## 6. Docs, website and mirror pipeline; exact check commands

### 6.1 Files affected (candidate list for the plan)

| Kind | Files |
|---|---|
| Specification/evidence docs | `docs/catalogue-spec.md` (s2 coverage contract, s4 identity table, s5 lookup contract, s11 register, s12 stage D0/D1 completion evidence), `docs/catalogue-d0-report.md` (status line, s1 table, s6 gate table with a "state at Phase 12 close" column), `docs/catalogue-search-feasibility.md`, `docs/catalogue-source-questions.md` (add per-request status: drafted-unsent / sent / replied), `docs/runtime-contracts.md` (catalogue object detail section; line 322 fix), `docs/execution-readiness.md` only if its D0/D1 rows are restated |
| Machine-readable evidence | `docs/data/catalogue-source-matrix.json` [new], `docs/data/catalogue-identity-vectors.json` [new], device measurement results JSON [new, after owner runs], extend or leave `docs/data/catalogue-paths-vectors.json` |
| Website | `website/content/catalogue-paths.mdx` (identity/states section, new coverage-and-rights section, labelling prototypes), possibly `website/content/offline.mdx` if cap or cache wording is repeated there (grep found no "Recents" there) |
| Mirrors | `website/content/source/manifest.json` entries for any new quoted file (new vectors/matrix JSON, new Dart contract file if excerpted) |
| Code | files in 5.2; `test/` counterparts; `pubspec.yaml` only if the probe adds `integration_test` |

### 6.2 Sync tool and exact commands (copied from the repo)

Sync: `node scripts/sync-source.mjs` (copy) and `node scripts/sync-source.mjs --check` (fail if a copy differs) from `website/`, or `npm run sync` [repo-verified website/package.json:`"sync": "node scripts/sync-source.mjs"`; website/scripts/sync-source.mjs header lines 1-5]. After adding a file to the manifest, run sync; the manifest currently lists 94 files [repo-verified `python3 json` count].

Website verification order, "every time" [repo-verified website/AGENTS.md "Workflow"]: `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, then `npm run check -- --http prod` (the last needs a prior `npm run build`). Phase 11 ran exactly: `node website/scripts/sync-source.mjs --check (91 copies match); cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod` [repo-verified .planning/phases/11-astronomy-contract-completion/11-14-SUMMARY.md:125]. Catalogue prototype checks: `npm run check:catalogue` = `cd .. && python3 scripts/astr_catalogue_paths.py --check && dart run scripts/astr_catalogue_paths.dart` [repo-verified website/package.json:`check:catalogue`]. Visual changes need desktop and narrow screenshots (AGENTS "Workflow").

Flutter, per the repo's recorded practice: `flutter test --no-pub <paths>` per task; `flutter analyze <changed paths>`; full `flutter test` at the end. **Do not run an unscoped `flutter analyze` as a gate**: it fails with errors from mirrored website sources and `archive/` (Phase 11-13: "flutter analyze (repository) exit 1: 2,780 errors (2,778 in website/content/source mirrors, 2 in archive/) ... `flutter analyze lib test scripts` 0 errors, 35 warnings, 1,267 infos" [repo-verified 11-13-SUMMARY.md:146-147]). Baselines run this session: `flutter test --no-pub test/features/catalog/ test/core/engine/database/` -> "All tests passed!" with 189 passing, 8.6 s total.

### 6.3 React/TypeScript requirement for non-UI catalogue work

ROADMAP: "non-UI work documents the applicability rather than adding arbitrary React UI" and "Scientific TypeScript examples must stay aligned with the Python/Dart references where they expose the same calculation" [repo-verified .planning/ROADMAP.md:17-21]. Phase 12 adds no visible component. The plan should (1) record in each task summary that no React component is affected, (2) keep `catalogue-paths.mdx` at exactly one `CodeTabs` with Python and Dart panels (the check requires one `CodeTabs` with a second panel, `check-docs.mjs:780-781`), and (3) state whether the normaliser/identity vectors get a TypeScript port. There is no TypeScript catalogue port today (grep of `website/src/lib` found no catalogue module), and the existing TS-port mechanism (`src/lib/sky-vectors.ts` `assertAstrVectors()` called during page render) would require adding a vector check to the site build. Recommendation: **record "not applicable: no UI, no TypeScript calculation exposed" and share the JSON vectors so a future PWA port can be verified**; if the owner wants a TS port anyway it is a separate, explicit scope item that touches `check-docs`/`src/lib` (a protected area per website/AGENTS.md). Flagged as Open Question 4.

## 7. Stale Recents-cap check (file by file, grep run this session)

Command: `grep -rn -i "21st|twenty-first|twenty-one|21 distinct|20th|20 recent|20 distinct|last 20|20 most"` plus `at most 20`, `20-object`, `twenty` across `docs/*.md`, `.planning/ROADMAP.md`, `REQUIREMENTS.md`, `PROJECT.md`, `STATE.md`, `website/content/**/*.mdx`, `lib`, `test`.

| File named by CONTEXT | State in the working tree |
|---|---|
| `.planning/REQUIREMENTS.md` CAT-06 | already "at most 40" [repo-verified REQUIREMENTS.md:47] |
| `.planning/ROADMAP.md` Phase 15 criterion 3 | already "Popular and 40 distinct Recents ... the 41st open evicts" [repo-verified ROADMAP.md:241] |
| `docs/catalogue-spec.md` | already 40 (lines 36, 73, 157, 161, 163, 173, 207, 261) |
| `docs/runtime-contracts.md` table row "Object details/orbits" | already "At most 40 distinct opened objects" (git diff shows 20 -> 40) |
| `docs/next-steps.md` | already 40 (lines 21, 23, 133, 251, 255) |
| `docs/catalogue-search-feasibility.md` | already "cap raised from 20 to 40 on 2026-12-06" (line 80) |
| `docs/session-handoff.md` | already "40-object Recents" (line 73) |
| **`docs/runtime-contracts.md:322`** | **STALE**: "5. Twenty-one distinct object opens, alias reopens, eviction while fetch is in flight, restart and stale orbit: exactly the agreed Recents retention, no invalid predictions." Must become forty-one |

Important process fact: all of the other edits are **uncommitted working-tree modifications** (`git status` shows ` M` for `docs/catalogue-spec.md`, `docs/next-steps.md`, `docs/runtime-contracts.md`, `docs/session-handoff.md`, `docs/catalogue-search-feasibility.md`, `.planning/ROADMAP.md`, `.planning/REQUIREMENTS.md`); `git diff HEAD --stat` shows the five `docs/` files changed. The plan must include committing the docs edits (repo root commit, explicit paths) and must **not** stage `.planning/*`. No other code, test or website file contains a cap of 20 (grep found none).

## Assumptions Log

| # | Claim | Section | Risk if Wrong |
|---|-------|---------|---------------|
| A1 | `integration_test` resolves from the Flutter SDK and is adequate for on-device timing in profile mode | Standard Stack, 3.2 | Harness needs a different runner; Wave 0 effort grows |
| A2 | Android `minSdk` floor equals Flutter 3.35.1's `flutter.minSdkVersion` (exact number not read) | 3.2 | Wrong low-end reference class for Android |
| A3 | Scope bit separating device-minted IDs from hosted IDs is acceptable under D-08 ("minted once") | 5.3 | One-way: wrong choice means a redirect migration across installed data |
| A4 | Identity-record bounds (512 B per record, 1,000-record container, pin saved refs) | 5.4 | Too small loses discoverability; too large wastes storage; needs owner/planner confirmation |
| A5 | Illustrative per-install read model (3 reads/lookup, 20 lookups/day) | 3.3 | Exposure estimate off; replace with owner-chosen caps and O3 data |
| A6 | R2 GB means 10^9 bytes and the 5 GB ceiling + 1.5 GB zone fits 10 GB | 3.3 | Headroom smaller than stated |
| A7 | Dashboard reads and `wrangler`-style control-plane calls are not billed as Class A/B | 3.3 | Owner steps cost something; trivial amounts |
| A8 | AT-HYG's CC BY-SA relabelling of Gaia/Hipparcos-derived data is legally unresolved, so candidate only | 2.2 | If acceptable, a bright-star source with simpler build exists; if not, nothing is lost |
| A9 | Hipparcos main catalogue has about 118,000 stars (from training knowledge, not fetched) | 2.4 | Core-size estimate off; replace with measured rows |
| A10 | Edge cache serves range requests from cached full objects on a custom domain | 3.3 | Class B reads higher than modelled; O3 measures it |
| A11 | CDS VI/49 constellation data licence text is acceptable; only a search summary was read | 2.2 | Constellations stay `no source selected` until the licence is read |
| A12 | The ESA page quotes obtained through the fetch tool's summariser are verbatim | 2.1 | Owner should spot-check the three ESA URLs |

## Open Questions

1. **Scope bit and live-only IDs (A3).** What we know: D-08 forbids deriving IDs and wants minting once; live-only objects cannot be minted by the offline builder. Unclear: whether the owner accepts device-minted IDs for live-only objects. Recommendation: raise it as a checkpoint before the genesis ledger is committed; default to the two-scope design.
2. **Saved references.** What we know: nothing persists object references today and the product decision says saving does not pin payloads. Unclear: whether a "saved object" feature exists in the launch scope beyond the contract boundary. Recommendation: contract-only (`SavedObjectReference`), tested with synthetic data; do not build UI.
3. **Low-end reference devices.** Unclear: which physical iOS/Android phones the owner has and whether a low-end Android is available. Recommendation: owner supplies the list as the first human checkpoint; if no low-end phone exists, record that the class is **not measured** rather than substituting an emulator.
4. **TypeScript port of the normaliser/identity vectors.** Recommendation above is "not applicable, shared JSON"; confirm with the owner because the ROADMAP gate says working React/TypeScript examples for affected calculations.
5. **Bright-star source.** Hipparcos (stated CC BY-NC position) vs AT-HYG (candidate, licence chain). Recommendation: Hipparcos I/239 for the core measurement; AT-HYG stays candidate.
6. **Whether to write the optional ESA confirmation.** Non-gating by CONTEXT; leave it to the owner.

## Environment Availability

| Dependency | Required By | Available | Version | Fallback |
|------------|------------|-----------|---------|----------|
| Flutter | Dart tests, analyze | ✓ | 3.35.1 / Dart 3.9.0 | — |
| Python 3 | `astr_catalogue_paths.py --check`, matrix validator | ✓ | `python3` ran the checks | — |
| Dart CLI | `dart run scripts/astr_catalogue_paths.dart` | ✓ | 3.9.0 | — |
| `sqlite3` CLI | inventory, prototype core | ✓ | `/usr/bin/sqlite3` | — |
| Node/npm + `website/node_modules` | website gates | ✓ (directory present; not exercised this session) | not read | — |
| Physical iOS phone, physical Android phone, low-end phone | D-05 | ✗ not verifiable from the agent | — | None allowed (D-05); record "not measured" |
| Cloudflare dashboard/account access | D-06 O1-O5 | ✗ owner only | — | None; gates stay open |
| Network to OpenNGC GitHub raw | fixture downloads | ✓ (worked, slow) | — | pin by SHA-256 in the matrix |
| `gsd-tools` package legitimacy check | none needed | not run | — | no packages |

**Missing with no fallback:** physical devices and Cloudflare access (owner-gated). **Missing with fallback:** none.

## Validation Architecture

Nyquist validation is enabled (`workflow.nyquist_validation: true` [repo-verified .planning/config.json]).

### Test Framework
| Property | Value |
|----------|-------|
| Framework | `flutter_test` (Flutter 3.35.1), plus Python scripts and the website `check-docs.mjs` |
| Config file | `pubspec.yaml`, `analysis_options.yaml`, `website/package.json` |
| Quick run command | `flutter test --no-pub test/features/catalog/domain test/features/catalog/data` |
| Full suite command | `flutter test` ; `flutter analyze lib test scripts` ; `python3 scripts/astr_catalogue_paths.py --check && dart run scripts/astr_catalogue_paths.dart` ; website chain of 6.2 |
| Baseline | 189 passed for `test/features/catalog/ test/core/engine/database/`; Python and Dart prototype checks pass (this session) |

### Phase Requirements -> Test Map

| Success criterion | Behaviour | Test type | Automated command | File exists? |
|---|---|---|---|---|
| SC1 (CAT-01) every family x mode has coverage and rights status; unresolved permissions are gates | Matrix JSON complete, controlled vocabulary, no `cleared*` without licence+release+attribution, candidates never `adopted`, every `drafted-unsent` request listed | script | `python3 scripts/catalogue_matrix_check.py` [new] | ❌ Wave 0 |
| SC1 | Docs tables equal the JSON; no doc says D0 complete | script + grep | same script compares the markdown tables; `grep -n "D0 is complete" docs` empty | ❌ Wave 0 |
| SC2 (CAT-01) measurements justify budgets | Results JSON has `isPhysicalDevice: true`, profile/release build, named device fields, cold/warm timings, bytes; budget arithmetic: published bytes + retained releases <= 5 GB, zone bytes included, exposure table recomputes | script | `python3 scripts/catalogue_capacity_check.py docs/data/catalogue-device-measurements.json` [new] | ❌ Wave 0 (and data needs the human run) |
| SC2 | Prototype core build is reproducible: same input hashes give the same row counts (13,371 objects) | script | `python3 scripts/catalogue_core_probe.py --inputs <dir> --check` [new, prototype-labelled] | ❌ Wave 0 |
| SC3 (CAT-02) one contract | `CatalogLookup` exhaustive, outage never NotFound, incomplete scope never confirmed miss | unit | `flutter test --no-pub test/features/catalog/domain/identity/catalog_lookup_test.dart` | ❌ Wave 0 |
| SC3 | Adapter maps every `Availability` x `FailureReason`; seed miss -> NotFound(incomplete) | unit | `flutter test --no-pub test/features/catalog/data/legacy/legacy_catalog_lookup_adapter_test.dart` | ❌ Wave 0 |
| SC3 | Redirects: merge, split -> ambiguous, retire -> resolved(retired), cycle and depth cap -> unavailable | unit | `.../identity_redirects_test.dart` | ❌ Wave 0 |
| SC3 | `ObjectId` codec: 13-char round trip, values above 2^53 stay strings, scope bit, rejects bad charset | unit | `.../object_id_test.dart` | ❌ Wave 0 |
| SC3 | Legacy table covers all 32 seed IDs, 7 SQLite rows (4 stars + 3 DSO, namespaced), 10 `CelestialBody` names; every legacy ID resolves to one canonical ID; Sirius/Vega/Betelgeuse/M31/M42/M45 collapse across seed and SQLite | unit | `.../legacy_id_table_test.dart` (reads the real seed list to compare, so a new seed row fails the test) | ❌ Wave 0 |
| SC3 | Saved-reference migration preserves caller metadata; saved locations and prefs untouched | unit | `.../legacy_reference_migrator_test.dart` using synthetic stored refs and the real Hive/GetStorage key names | ❌ Wave 0 |
| SC3 | Router: `/catalog/sirius` resolves to the canonical route; unknown ID shows missing coverage not absence | widget | `flutter test --no-pub test/app/router/...` (extend `object_detail_screen_test.dart`) | ❌ Wave 0 |
| SC3 | Identity record serialises <= 512 B for worst OpenNGC alias set (11 aliases truncated to 8), rejects oversize | unit | `.../identity_record_test.dart` | ❌ Wave 0 |
| SC4 fixture/doc agreement | Dart tests and Python check read the same `docs/data/catalogue-identity-vectors.json` (resolved M31 via 4 aliases; M45 in addendum; Eagle Nebula and Antennae ambiguous; IC0011 merge; IC0067 retired; `C/2025 R3` variants one key, `-A`/`-B` distinct; PAN-STARRS synthetic ambiguous; outage not a miss) | unit + script | Dart test above and `python3 scripts/astr_catalogue_paths.py --check` extended | ❌ Wave 0 |
| SC4 | Website mirror byte-equal; page builds; prototypes/candidates labelled | script | `node website/scripts/sync-source.mjs --check` ; website chain | ✅ tool exists, new manifest entries needed |
| SC4 | Prototype/candidate labelling | grep | `grep -n -i "adopted" docs/catalogue-*.md website/content/catalogue-paths.mdx` reviewed against the matrix (no candidate marked adopted) | manual review |
| Stale cap | no "twenty-one"/"20" cap remains | grep | `grep -rn -i "twenty-one\|at most 20\|20-object" docs .planning/ROADMAP.md .planning/REQUIREMENTS.md website/content` returns nothing | ✅ command only |

Manual-only items, with justification: physical-device runs (D-05), bucket/domain steps O1-O5 (Cloudflare account), sending requests (D-03), genesis-ID approval (one-way decision), visual review of the website page.

### Sampling Rate
- **Per task commit:** the closest `flutter test --no-pub <files>` plus `flutter analyze <changed paths>`; for data/doc tasks the matching Python script; `git diff --check`.
- **Per wave merge:** all catalogue tests, `python3 scripts/astr_catalogue_paths.py --check`, `dart run scripts/astr_catalogue_paths.dart`, `node website/scripts/sync-source.mjs --check`.
- **Phase gate:** full `flutter test`, `flutter analyze lib test scripts` (0 errors; existing warnings are baseline), and the full website chain (6.2) before `/gsd-verify-work`. Report unrun checks as not run.

### Wave 0 Gaps
- [ ] `test/features/catalog/domain/identity/*_test.dart`, `test/features/catalog/data/legacy/*_test.dart` covering SC3
- [ ] `docs/data/catalogue-identity-vectors.json` plus a Python/Dart reader (SC4)
- [ ] `docs/data/catalogue-source-matrix.json` and `scripts/catalogue_matrix_check.py` (SC1)
- [ ] `scripts/catalogue_capacity_check.py`, results schema, probe harness `integration_test/catalogue_capacity_probe_test.dart`, `integration_test` dev dependency (SC2)
- [ ] `scripts/catalogue_core_probe.py` prototype core build (SC2/G6)
- [ ] Manifest entries and `catalogue-paths.mdx` sections for the new quoted files (SC4)

## Security Domain

`security_enforcement` is enabled (absent = enabled; config shows `security_asvs_level: 1`).

### Applicable ASVS Categories
| ASVS Category | Applies | Standard Control |
|---------------|---------|-----------------|
| V2 Authentication | no (no accounts) | — |
| V3 Session Management | no | — |
| V4 Access Control | no (no server) | Public static files only; kill switch documented |
| V5 Input Validation | **yes** | `ObjectId.tryParse` validates route parameter charset/length before any lookup; normaliser handles case/space; alias, name and record size caps; JSON ledger/vector parsing with bounded sizes; never accept a user-supplied URL (registered hosts only, spec s10) |
| V6 Cryptography | partial | SHA-256 via `package:crypto`; secure random via `Random.secure()`; never hand-roll |
| V8 Data Protection | **yes** | Identity record is on-device only; no raw search text or precise location in logs/diagnostics; spec s5 privacy rule: queries carry no location |
| V12 Files/Resources | **yes** | Range responses validated; size caps on downloaded/parsed files; redirect depth cap |
| V14 Configuration | yes | No secrets in docs; Cloudflare tokens stay outside the repo |

### Known Threat Patterns for this stack
| Pattern | STRIDE | Standard Mitigation |
|---------|--------|---------------------|
| Crafted route param / alias text (very long, control chars) used as provider/cache key | Tampering | Parse to `ObjectId`/normalised key first; reject over-length; never interpolate into URLs without encoding |
| Redirect table cycle or very long chain | Denial of service | Depth cap and cycle detection returning `CatalogUnavailable(malformedResponse)` |
| Tampered ledger or index (ID reassignment) | Tampering / Spoofing | Ledger hash recorded in the release manifest; build rejects a changed ID for an existing key |
| Provenance/licence relabelling (SA/NC stripped) | Repudiation (legal) | `licenceRef`/`attributionRef` mandatory fields; matrix check rejects cleared rows without them |
| Public bucket read amplification (cost denial) | Denial of service | Byte ceiling, client read caps, edge cache, documented kill switch; alerts informational only |
| Outage presented as absence | Information integrity | Sealed result invariant and tests |
| Raw search text or location in diagnostics | Information disclosure | Redaction by default (spec s10) |

## Sources

### Primary (HIGH confidence, read this session)
- Repository files cited inline with line ranges; `CLAUDE.md`; `website/AGENTS.md`; `docs/catalogue-*.md`; `docs/runtime-contracts.md`; `docs/next-steps.md`; `docs/execution-readiness.md`; `.planning/ROADMAP.md`, `REQUIREMENTS.md`, `STATE.md`, `config.json`; `cloudflare/worker.js`, `cloudflare/wrangler.toml`; `scripts/upload_to_r2.py`; `assets/db/astr.db` via `sqlite3`.
- Local checks run: `python3 scripts/astr_catalogue_paths.py --check`, `dart run scripts/astr_catalogue_paths.dart`, `flutter test --no-pub test/features/catalog/ test/core/engine/database/`, Dart language-version probe, OpenNGC statistics script.
- https://www.cosmos.esa.int/web/esdc/terms-and-conditions, https://www.cosmos.esa.int/web/gaia-users/license, https://www.cosmos.esa.int/web/hipparcos/catalogues (retrieved 2026-12-06)
- https://developers.cloudflare.com/r2/pricing/ and https://developers.cloudflare.com/r2/buckets/public-buckets/ (2026-12-06)
- https://raw.githubusercontent.com/mattiaverga/OpenNGC/v20260501/README.md and `database_files/NGC.csv`, `addendum.csv`; https://github.com/mattiaverga/OpenNGC (2026-12-06)
- https://codeberg.org/astronexus/athyg (AT-HYG v4.0 licence), https://cobs.si/help/data_policy/ (2026-12-06)

### Secondary (MEDIUM confidence)
- Web search summaries: Cloudflare budget alerts page `https://developers.cloudflare.com/billing/manage/budget-alerts/` (page not opened); CDS VI/49 constellation data `https://cdsarc.cds.unistra.fr/viz-bin/ReadMe/VI/49` (licence text not read).
- Fetch results were produced through a summarising model; verify the ESA quotes by eye.

### Tertiary (LOW confidence, assumptions)
- A1-A12 in the Assumptions Log.

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH, nothing new is added; language-level constraints were probed.
- Architecture/contract design: MEDIUM-HIGH, follows existing repo patterns; names and bounds are recommendations.
- Migration inventory: HIGH, every number comes from files or `sqlite3` read this session.
- Rights/matrix: MEDIUM, ESA and candidate licences re-read this session, but legal effect of derivative chains is unresolved and replies are not in.
- Cost/measurement design: MEDIUM, exposure arithmetic is a model; nothing about devices or the bucket is measured.
- Pitfalls: HIGH for items verified from data or code; MEDIUM for edge-cache behaviour.

**Research date:** 2026-12-06
**Valid until:** about 30 days for repo facts (the working tree has uncommitted edits); re-check provider terms and Cloudflare pricing before any publication decision.
