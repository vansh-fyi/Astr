# Execution readiness — 2026-10-11

Product and design decisions are settled in [next steps](next-steps.md). Begin prerequisite R and bounded D0 investigation now, then A in the documented order. This is not D0 clearance or launch certification. Unknown scientific accuracy, source permissions and device performance cannot be closed by planning prose.

## Verified external constraints

### Fonts

The official [Satoshi download](https://api.fontshare.com/v2/fonts/download/satoshi), retrieved 2026-10-11, contains `Satoshi_Complete/License/FFL.txt`, ITF Free Font License version 2.0 dated 17 Aug 2026. Section 01 explicitly permits mobile/desktop application embedding and self-hosting for the licensee's own applications. Sections 02/05 prohibit unauthorised alterations, including subsetting and format conversion, and independent font distribution; section 02 preserves the embedding grant. This resolves the app-embedding concern for Astr's own UI. Preserve original files, fetch from Fontshare, keep fonts out of git, and verify the shipped fonts are unchanged. No font substitution is needed.

Archive SHA-256: `4db05804b9d6e33985caa64a4d53bc59f3780933be3154f05272bc4625e8ff22`.
Licence SHA-256: `145e7fe2429a3336ba215c070ef722000e01348a3e1baaa127e871bb5012f554`.
Temporary evidence: `/tmp/astr-satoshi-planning.zip`. Preserve release evidence before this temporary file disappears; do not assume later downloads have identical bytes. Reference: [Fontshare licence](https://www.fontshare.com/licenses/itf-ffl).

Inter's [official v4.1 licence](https://raw.githubusercontent.com/rsms/inter/v4.1/LICENSE.txt) is SIL OFL 1.1 and permits software bundling; retain copyright and licence notices. A3 installs Inter body styles and Satoshi headings/component labels using the website's type roles. Build verification must check font assets and notices, not just visual appearance.

### Weather

Open-Meteo's [forecast documentation](https://open-meteo.com/en/docs) supports `past_days=2`, `forecast_days=3`, multiple coordinates and Unix timestamps. Use `timeformat=unixtime`, resolve the IANA timezone and convert each instant locally; the documented ISO response offset does not track DST changes within a response. Validate coverage at local calendar boundaries, fetching boundary hours where needed. Past values from this endpoint remain model data, not verified observations.

The [free API terms](https://open-meteo.com/en/terms) restrict use to non-commercial purposes and fewer than 10,000 calls/day, 5,000/hour and 600/minute. Astr's no-advertising/no-purchase/no-tip scope fits the stated non-commercial direction; production request volume remains an engineering gate. Three locations refreshed separately every half-hour mean up to 144 scheduled HTTP requests per continuously foregrounded device-day, plus open/resume/switch requests. This arithmetic is not the provider's billing unit or proof of a per-device quota. Measure weighted usage and shared-IP behaviour; batching does not establish unlimited free capacity. Preserve backoff and cached display.

### Catalogue and cost

[JPL policy](https://ssd-api.jpl.nasa.gov/doc/index.php) requires serial requests, reuse of results, backoff and an application-specific User-Agent with correct product, version and contact. Configure a real public project contact before new operational probes. No messages to providers are authorised by this plan.

[Quaero documentation](https://ssp.imcce.fr/webservices/ssodnet/) supports name discovery with wildcard and fuzzy matching, including aliases from multiple source families. This establishes a candidate API, not cleared bulk index rights, freshness guarantees or measured recall. Retain the existing candidate status.

[R2 pricing](https://developers.cloudflare.com/r2/pricing/) provides a shared Standard-storage free allowance, then charges for excess usage. Alerts, client rate limits and LRU caches do not guarantee a zero bill for a publicly reachable origin. D0 must demonstrate an enforceable delivery limit or a zero-cost alternative consistent with the owner's no-catalogue-server requirement before publication. Do not silently relax that requirement, add a Worker, or claim a billing cap exists.

The [runtime contracts](runtime-contracts.md) now define the observer generation, availability envelope, cache ownership and migration/failure fixtures for R2/R3. Implementation and passing tests remain required.

## Work packages and stop conditions

| Package | Concrete output and checks | Blocks |
| --- | --- | --- |
| R1 baseline | Active provider/caller inventory; Flutter analysis/test baseline; current routing, cache and database contracts; list existing failures with logs | Acceptance of new screens; not read-only research |
| R2/R3 contracts | Observer generation ID and cancellation rules; UTC intervals/IANA timezone; typed data availability; dataset/schema/model versions; weather/Recents/index ownership and late-write rules; migration fixtures | Provider integration and screen acceptance |
| D0 source closure | Per-family, per-search-mode release matrix; source terms and attribution; alias/crossmatch sample; exact/miss/typo/truncation tests; permission requests only where published terms do not resolve use | Affected production adapter/index publication; final C4 |
| D0 capacity closure | Real index partitions and bytes/read counts; cold/warm measurements on named phones; bucket inventory, shared zone usage and enforced zero-cost delivery evidence | Frozen catalogue budgets and production publication |
| A2–A5 foundations | Byte-identical website token mirrors; documented fonts; deprecated aliases/theme; guarded migration allow-list | Component/screen migration |
| A6/A7 and C1 | Website-first navigation with four working tabs and a centre action opening the implemented Sky Map; documented cards; red-mode states and responsive checks | C2 home composition |
| B1/B2 and R integration | One hourly sky provider using existing reference maths, resolved observer context and real moon/weather inputs; failures stay unavailable | Home/forecast verdict acceptance |
| B3 zone release | Inventory pipeline, pin ground/source data; region-held-out baseline; freeze adoption thresholds before evaluating candidates; regenerate/version/validate 25 locations; integrity and rollback rehearsal | Cleared for zone data by the owner decision of 2026-12-11: zr-20261210-legacy-1 is the launch dataset, released with its measured accuracy and limits ([zone specification](astr_zone_scale.md)) |
| B6/D2 engine | Inventory every sweph caller; select exact JPL kernels and implementation, permitted redistribution, supported dates and family accuracy limits; independent fixtures; remove sweph from release binaries | Scientific launch acceptance across screens |
| D1–D5 catalogue | Repository contracts, recoverable build/packs, one end-to-end search/detail/observing slice, then complete declared corpus and all search modes | C4 final acceptance; a working core is not scope completion |
| C2–C7 completion | Website components first; loading/data/stale/offline/error/empty states; tokens and accessibility; no mock graphs | E qualification |
| E/F | Physical-device evidence, recovery/rollback, privacy and asset provenance, clean platform builds, store disclosures | Submission |

Keep A–F and C1–C7 order from the main plan. B and D may progress as their dependencies clear, as already specified. Do not wait for catalogue publication rights to copy tokens or establish observer contracts. Do not accept dependent functionality before its evidence gates pass.

## Clarifications that close planning ambiguities

- Remove Clarity and its dependency during implementation to satisfy the agreed no-tracking policy; this does not need another monetisation/privacy preference question. Network providers still require accurate store disclosures.
- The owner decided on 2026-12-11 that zr-20261210-legacy-1 is the launch zone dataset. It is released with its measured accuracy (130 ground stations in zones 1 to 6: bias +0.151 mag/arcsec², RMSE 1.015, exact zone 40.1%, within one zone 78.0%) and its limits (zones 7 to 9 are not validated). A later zone release follows the same build, check, upload and activation process and must publish its own measured accuracy. Any later calibration must never tune acceptance thresholds after seeing held-out results.
- Preserve existing numeric performance/storage targets as provisional until measurements justify them. Freeze limits in D0 with hardware/network/release provenance. Inventing final numbers now would not finish feasibility work.
- Proposed operational start: provider-independent contracts and foundation migration. No bulk provider download, production publication or blanket source adoption follows from this document.

## Inputs still needed

Physical Android/iOS models for real-device qualification and a public project contact for JPL requests were requested from the owner. They do not block local contracts or foundation work. If source permission remains ambiguous after research, prepare the exact request and ask for explicit sending instructions; existing drafts remain unsent.

## R1 baseline before implementation

`flutter analyze` completed on 2026-10-11 with exit 1: 2,406 findings (514 errors, 104 warnings, 1,788 informational findings). It scans archived files and website source mirrors as well as the application; total findings are not an application compile-error count. Record scope separately before fixing anything. Log: `/tmp/astr-planning-analyze.log`.

Baseline live-code mismatches (some are now addressed in the unaccepted working changes; see the handoff):

- `lib/features/context/presentation/providers/astr_context_provider.dart` restores manual place/date and silently falls back through `_getLastKnownOrDefault`; R2 requires fresh-context acquisition and explicit fallback choice.
- `lib/features/data_layer/services/remote_zone_service.dart` collapses missing cells, network errors and malformed responses to null; its repository has a pristine-dark-sky default. R3 needs typed absence/failure/coverage before wiring verdicts.
- `lib/main.dart` wraps the app in Clarity; `pubspec.yaml` includes Clarity and sweph. Remove tracking and replace the ephemeris dependency before launch.
- `lib/features/dashboard/presentation/widgets/altitude_graph.dart` still draws sine-based trajectories; replace it with engine-backed samples under B/D and the website graph component.

These are existing defects, not regressions introduced by the planning edits. R1 is started, not complete.

`flutter test --reporter expanded` completed with exit 1: **521 passed, 29 skipped, 5 failed**. Two failures concern zone-failure launch handling, two concern dashboard location labels, and one concerns highlights visibility. Native-dependent skips remain device work. Exact failure names and analysis breakdown are preserved in [baseline evidence](data/execution-baseline.json); The original temporary test log is no longer reliable; use the checked-in baseline record for those counts. Fix or deliberately replace these expectations under R/C before claiming a clean foundation.

## Execution checkpoint — 2026-10-11

The owner requested an accurate checkpoint before a new session. [Session handoff](session-handoff.md) is the resume entry point. Latest rerun: **537 Flutter tests passed, 29 skipped, zero failed**; application analysis has **673 findings, zero errors** (exit 1); **14 Worker tests passed**; website consistency checks pass with **56 matching source copies**. See [durable verification evidence](data/reliability-checkpoint.json).

Background refresh is deliberately deferred so foreground code owns Hive writes. Last-known timestamps, cache restore edge cases, lifecycle policy and remote-zone validation fixtures were corrected and covered by tests. Generated changes/deletions were reviewed and the suite passes without obsolete mocks.

This closes the automated reliability checkpoint, not R2/R3 or full A acceptance. Observer elevation/intervals, provenance/version envelopes, dataset-release integrity, visual/device checks and full website build/HTTP validation remain open. Only A2 token mirrors are in place; theme, fonts and navigation are pending. Implementation checkpoint is committed as `4e32e35`; no Worker deployment or dataset publication was made. Resume from the handoff without repeating completed fixes.
